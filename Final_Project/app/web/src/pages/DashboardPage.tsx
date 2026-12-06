// Findings dashboard: each chart reads one approved reporting view through GET /api/findings/...
import {
  Bar, BarChart, CartesianGrid, LabelList, Legend, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis,
} from "recharts";
import type { Row } from "../api";
import { Card, Empty, HowItWorks, Table, useData } from "../ui";
import { chartColors, useTheme } from "../theme";

// Chart colours follow light / dark mode (validated for colour-blind readers in both).
// Text always uses the text colours, never the series colours.
function useChart() {
  const c = chartColors(useTheme().theme);
  return {
    ...c,
    tick: { fill: c.ink2, fontSize: 12 },
    tooltip: {
      contentStyle: { background: c.tooltipBg, border: `1px solid ${c.grid}`, borderRadius: 8, color: c.ink },
      labelStyle: { color: c.ink },
      itemStyle: { color: c.ink },
    },
  };
}

const short = (text: unknown, max = 60) => {
  const s = String(text ?? "");
  return s.length > max ? s.slice(0, max - 1) + "…" : s;
};
const num = (v: unknown) => Number(v ?? 0);

function HorizontalBars({ rows, labelKey, valueKey, unit, height = 340, labelWidth = 220 }: {
  rows: Row[]; labelKey: (r: Row) => string; valueKey: string; unit: string; height?: number; labelWidth?: number;
}) {
  const c = useChart();
  const data = rows.map((r) => ({ label: labelKey(r), value: num(r[valueKey]) }));
  return (
    <ResponsiveContainer width="100%" height={height}>
      <BarChart data={data} layout="vertical" margin={{ left: 8, right: 48 }}>
        <CartesianGrid horizontal={false} stroke={c.grid} />
        <XAxis type="number" tick={c.tick} stroke={c.axis} unit={unit} />
        <YAxis type="category" dataKey="label" width={labelWidth} stroke={c.axis} interval={0}
          tick={({ x, y, payload }) => (   // one line per name (Recharts would wrap long names)
            <text x={x} y={y} dy={4} textAnchor="end" fontSize={11} fill={c.ink2}>{payload.value}</text>
          )} />
        <Tooltip formatter={(v) => [`${v}${unit}`, "Value"]} cursor={{ fill: c.cursor }} {...c.tooltip} />
        <Bar dataKey="value" fill={c.series[0]} barSize={14} radius={[0, 4, 4, 0]} isAnimationActive={false}>
          <LabelList dataKey="value" position="right" fill={c.ink} fontSize={11} formatter={(v: number) => `${v}${unit}`} />
        </Bar>
      </BarChart>
    </ResponsiveContainer>
  );
}

export default function DashboardPage() {
  const { data, error } = useData([
    "findings/q1", "findings/q2", "findings/q3", "findings/q4", "findings/q5", "findings/methods", "findings/kaggle",
  ]);
  const c = useChart();
  if (error) return <p className="rounded-xl border border-bad-line bg-bad-bg px-4 py-3 text-sm text-bad-ink">{error}</p>;
  const q1 = data["findings/q1"] ?? [];
  const q2 = data["findings/q2"] ?? [];
  const q3 = data["findings/q3"] ?? [];
  const q4 = data["findings/q4"] ?? [];
  const q5 = data["findings/q5"] ?? [];
  const methods = data["findings/methods"] ?? [];
  const kaggle = data["findings/kaggle"] ?? [];
  if (q1.length === 0) return <Empty>Loading the findings from Oracle…</Empty>;

  // Q2 as one row per year with one column per care level (3 care levels, to stay readable).
  const levels = [["ADULT", c.series[0]], ["ICU", c.series[1]], ["PEDIATRIC", c.series[2]]] as const;
  const labelOffset = { ADULT: -4, ICU: 12, PEDIATRIC: 4 };   // ADULT and ICU end close together
  const years = [...new Set(q2.map((r) => num(r.stat_year)))].sort();
  const trend = years.map((year) => {
    const point: Record<string, number | string> = { year: String(year) };
    for (const [level] of levels) {
      const row = q2.find((r) => num(r.stat_year) === year && r.care_level === level);
      if (row) point[level] = num(row.occupancy_pct);
    }
    return point;
  });

  // The three findings, written from the data.
  const top = q1[0];
  const complete = q2.filter((r) => r.care_level === "ADULT" && r.complete_year === "Y")
    .sort((a, b) => num(a.stat_year) - num(b.stat_year));
  const first = complete[0];
  const last = complete[complete.length - 1];
  const best = methods[0];
  const other = methods[1];
  const findings = [
    {
      title: "Some wards are over full",
      value: `${top.occupancy_pct}%`,
      text: `${top.ward_type} at ${top.hospital_name} had the highest occupancy over the last 12 months, `
        + `and was above 100% in ${top.months_over_100} of ${top.months_reported} months.`,
    },
    {
      title: "Adult wards are getting fuller",
      value: `${first?.occupancy_pct}% → ${last?.occupancy_pct}%`,
      text: `National adult-ward occupancy went from ${first?.occupancy_pct}% in ${first?.stat_year} `
        + `to ${last?.occupancy_pct}% in ${last?.stat_year} (complete years only).`,
    },
    {
      title: "The simpler forecast is more accurate",
      value: `${best?.mae_pct_points} pts`,
      text: `${best?.forecast_method} misses by ${best?.mae_pct_points} percentage points on average (MAE), `
        + `against ${other?.mae_pct_points} for ${other?.forecast_method}, tested on ${best?.forecasts_tested} `
        + `forecasts for ${best?.target_year}. It is the method used for the alerts.`,
    },
  ];

  const methodData = [
    { metric: "MAE (average miss)", ...Object.fromEntries(methods.map((m) => [m.forecast_method, num(m.mae_pct_points)])) },
    { metric: "RMSE (big misses count more)", ...Object.fromEntries(methods.map((m) => [m.forecast_method, num(m.rmse_pct_points)])) },
  ];

  return (
    <div className="space-y-4">
      <HowItWorks title="Where do these numbers come from? (click to open)">
        <p>Every chart reads one Oracle reporting view (v_q1 … v_q5) built on the real Chile Ministry of Health REM-20 data:
          monthly bed-days, discharges and deaths for every public hospital ward, 2014–2026
          (169,555 rows accepted, 3,202 rejected with a reason).</p>
        <p>The forecast is computed in PL/SQL with two methods and tested on a past year; the more accurate one is used for alerts.</p>
        <p>Hover over a bar or a point to see its exact value.</p>
      </HowItWorks>
      <div className="grid gap-4 md:grid-cols-3">
        {findings.map((f, i) => (
          <section key={f.title} className="fade-in rounded-xl border border-line border-t-4 border-t-accent bg-surface p-4 shadow-sm transition hover:-translate-y-0.5 hover:shadow-md">
            <p className="text-xs uppercase tracking-wide text-muted">Finding {i + 1}</p>
            <h2 className="font-semibold">{f.title}</h2>
            <p className="my-2 text-3xl font-semibold text-accent-text">{f.value}</p>
            <p className="text-sm text-muted">{f.text}</p>
          </section>
        ))}
      </div>

      <Card title="Q2 · Occupancy per year by type of ward" note="National average occupancy (%). 2026 is not a complete year yet.">
        <ResponsiveContainer width="100%" height={300}>
          <LineChart data={trend} margin={{ right: 120, top: 8 }}>
            <CartesianGrid vertical={false} stroke={c.grid} />
            <XAxis dataKey="year" tick={c.tick} stroke={c.axis} />
            <YAxis tick={c.tick} stroke={c.axis} unit="%" domain={[0, 100]} ticks={[0, 25, 50, 75, 100]} />
            <Tooltip formatter={(v, name) => [`${v}%`, name]} {...c.tooltip} />
            <Legend formatter={(value) => <span style={{ color: c.ink }}>{value}</span>} />
            {levels.map(([level, colour]) => (
              <Line key={level} dataKey={level} stroke={colour} strokeWidth={2} dot={{ r: 4 }} activeDot={{ r: 6 }}
                isAnimationActive={false}>
                <LabelList dataKey={level} content={({ x, y, value, index }) =>
                  index === trend.length - 1
                    ? <text x={Number(x) + 10} y={Number(y) + labelOffset[level]} fontSize={12} fill={c.ink}>{level} {value}%</text>
                    : null} />
              </Line>
            ))}
          </LineChart>
        </ResponsiveContainer>
      </Card>

      <Card title="Q1 · Wards with the highest occupancy" note="Last 12 months, average occupancy (%).">
        <HorizontalBars rows={q1} labelKey={(r) => short(`${r.hospital_name} · ${r.ward_type}`)} valueKey="occupancy_pct"
          unit="%" labelWidth={400} />
      </Card>
      <Card title="Q3 · Wards most often over 100%" note="Share of reported months with more patients than beds (%).">
        <HorizontalBars rows={q3} labelKey={(r) => short(`${r.hospital_name} · ${r.ward_type}`)} valueKey="pct_months_over_100"
          unit="%" labelWidth={400} />
      </Card>

      <div className="grid gap-4 lg:grid-cols-2">
        <Card title="Q4 · Deaths per ward type (latest year)" note="Mortality: deaths per 100 discharges (%). Top 10 ward types.">
          <HorizontalBars rows={q4.slice(0, 10)} labelKey={(r) => short(r.ward_type)} valueKey="mortality_pct" unit="%" />
        </Card>
        <Card title="Forecast methods compared" note="Error in percentage points when predicting 2025. Lower is better.">
          <ResponsiveContainer width="100%" height={340}>
            <BarChart data={methodData} margin={{ top: 16 }} barGap={2}>
              <CartesianGrid vertical={false} stroke={c.grid} />
              <XAxis dataKey="metric" tick={c.tick} stroke={c.axis} />
              <YAxis tick={c.tick} stroke={c.axis} />
              <Tooltip formatter={(v, name) => [`${v} pts`, name]} cursor={{ fill: c.cursor }} {...c.tooltip} />
              <Legend formatter={(value) => <span style={{ color: c.ink }}>{value}</span>} />
              {methods.map((m, i) => (
                <Bar key={String(m.forecast_method)} dataKey={String(m.forecast_method)} fill={c.series[i === 0 ? 0 : 1]}
                  barSize={36} radius={[4, 4, 0, 0]} isAnimationActive={false}>
                  <LabelList position="top" fill={c.ink} fontSize={12} />
                </Bar>
              ))}
            </BarChart>
          </ResponsiveContainer>
        </Card>
      </div>

      <Card title="Kaggle · Patients refused per service" note="Share of bed requests that were refused (%), 52 weeks.">
        <HorizontalBars rows={kaggle} labelKey={(r) => String(r.service)} valueKey="refusal_pct" unit="%" height={200} />
      </Card>

      <Card title="Q5 · Wards predicted to be highly occupied" note="Next-month forecast, highest first.">
        <Table rows={q5} columns={[["target_year", "Year"], ["target_month", "Month"], ["hospital_name", "Hospital"],
          ["ward_type", "Ward"], ["forecast_method", "Method"], ["predicted_occupancy_pct", "Predicted %"]]} />
      </Card>
    </div>
  );
}
