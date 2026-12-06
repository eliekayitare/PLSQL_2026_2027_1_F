// Daily work: the bed board, patients, admission requests and admissions.
// Every button calls one PL/SQL procedure through the API; Oracle decides if it is allowed.
import { useState, type FormEvent } from "react";
import { Badge, Button, Card, Empty, Field, HowItWorks, ResultBox, StatTile, Table, format, inputStyle, useAction, useData } from "../ui";

// Bed status colours always come with the status written as text (never colour alone).
const statusInfo: Record<string, { colour: string; tone: "ok" | "accent" | "warn" | "plain"; about: string }> = {
  AVAILABLE: { colour: "#0aac23", tone: "ok", about: "free, can be used" },
  OCCUPIED: { colour: "#257de0", tone: "accent", about: "a patient is in it" },
  CLEANING: { colour: "#fbb315", tone: "warn", about: "waiting for a nurse to confirm it is clean" },
  MAINTENANCE: { colour: "#9c9c9c", tone: "plain", about: "out of use" },
};
const filters = ["ALL", "AVAILABLE", "OCCUPIED", "CLEANING"] as const;

// Reads a submitted form as { fieldName: value }.
function formValues(event: FormEvent<HTMLFormElement>) {
  event.preventDefault();
  const form = event.currentTarget;
  const values = Object.fromEntries(new FormData(form)) as Record<string, string>;
  form.reset();
  return values;
}

// Occupancy bar with a line where the alert threshold is.
function OccupancyBar({ pct, threshold }: { pct: number; threshold: number }) {
  const over = pct >= threshold;
  return (
    <div className="relative mt-2 h-2.5 rounded-full bg-line" role="img"
      aria-label={`${pct}% occupied, alert at ${threshold}%`}>
      <div className="h-full rounded-full transition-all duration-500"
        style={{ width: `${Math.min(pct, 100)}%`, background: over ? "#e5484d" : "#257de0" }} />
      <div className="absolute top-[-4px] h-[18px] w-[2px] rounded bg-ink" style={{ left: `${Math.min(threshold, 100)}%` }}
        title={`Alert threshold ${threshold}%`} />
    </div>
  );
}

export default function BedsPage() {
  const { data, reload, loading } = useData(["departments", "beds", "patients", "requests", "admissions"]);
  const { result, run, busy, clear } = useAction(reload);
  const [filter, setFilter] = useState<(typeof filters)[number]>("ALL");
  const departments = data.departments ?? [];
  const beds = data.beds ?? [];
  const patients = data.patients ?? [];
  const pending = (data.requests ?? []).filter((r) => r.request_status === "PENDING");
  const active = (data.admissions ?? []).filter((a) => a.admission_status === "ADMITTED");
  const count = (status: string) => beds.filter((b) => b.bed_status === status).length;

  const patientOptions = patients.map((p) => (
    <option key={String(p.patient_id)} value={String(p.patient_id)}>
      {p.first_name} {p.last_name} ({p.hospital_number}, age {p.age})
    </option>
  ));
  const departmentOptions = departments.map((d) => (
    <option key={String(d.department_id)} value={String(d.department_id)}>{d.department_name}</option>
  ));

  if (loading) return <Empty>Loading the bed board from Oracle…</Empty>;

  return (
    <div className="space-y-4">
      <ResultBox result={result} onClose={clear} />

      <div className="grid grid-cols-2 gap-3 md:grid-cols-5">
        <StatTile label="Beds" value={beds.length} hint={`${departments.length} departments`} />
        <StatTile label="Available" value={count("AVAILABLE")} hint="ready for a patient" tone="text-ok-ink" />
        <StatTile label="Occupied" value={count("OCCUPIED")} hint={`${active.length} patients admitted`} tone="text-accent-text" />
        <StatTile label="Cleaning" value={count("CLEANING")} hint="nurse must confirm" tone="text-warn-ink" />
        <StatTile label="Waiting requests" value={pending.length} hint="need a nurse" />
      </div>

      <HowItWorks title="How a patient gets a bed (click to open)">
        <ol className="list-decimal space-y-1 pl-5">
          <li><strong>Receptionist</strong> registers the patient, then asks for a bed in a department.</li>
          <li><strong>Nurse</strong> approves the request (or admits directly). Oracle picks a free bed and checks the patient's age fits the department.</li>
          <li>The bed becomes <Badge>OCCUPIED</Badge>. A trigger writes this change to the bed history, and an alert is raised if the department passes its threshold.</li>
          <li><strong>Doctor</strong> recommends the discharge; <strong>nurse</strong> discharges. The bed goes to <Badge tone="warn">CLEANING</Badge>.</li>
          <li><strong>Nurse</strong> marks it clean and it is <Badge tone="ok">AVAILABLE</Badge> again.</li>
        </ol>
        <p className="text-muted">Try a forbidden action (for example an adult into Paediatrics, or any action as an inactive user): Oracle refuses it and the red message shows the exact rule.</p>
      </HowItWorks>

      <Card title="Bed board" note="Live status of every bed, read from Oracle."
        right={
          <div className="flex flex-wrap gap-1" role="group" aria-label="Show beds">
            {filters.map((f) => (
              <button key={f} onClick={() => setFilter(f)}
                className={`rounded-full px-3 py-1 text-xs font-medium transition ${
                  filter === f ? "bg-accent text-white" : "bg-surface-2 text-ink hover:bg-line"}`}>
                {f === "ALL" ? `All (${beds.length})` : `${f.toLowerCase()} (${count(f)})`}
              </button>
            ))}
          </div>
        }>
        <div className="mb-3 flex flex-wrap gap-3 text-xs text-muted">
          {Object.entries(statusInfo).map(([status, s]) => (
            <span key={status} className="flex items-center gap-1.5">
              <span className="h-2.5 w-2.5 rounded-full" style={{ background: s.colour }} />
              <strong className="text-ink">{status}</strong> {s.about}
            </span>
          ))}
        </div>
        <div className="grid gap-4 md:grid-cols-3">
          {departments.map((d) => {
            const shown = beds.filter((b) => b.department_id === d.department_id && (filter === "ALL" || b.bed_status === filter));
            return (
              <div key={String(d.department_id)} className="rounded-xl bg-surface-2 p-3">
                <div className="flex items-baseline justify-between">
                  <h3 className="font-semibold">{d.department_name}</h3>
                  <span className="text-sm tabular-nums text-muted">{d.occupied_beds}/{d.total_beds} · {d.occupancy_pct}%</span>
                </div>
                <OccupancyBar pct={Number(d.occupancy_pct)} threshold={Number(d.alert_threshold_pct)} />
                <p className="mb-2 mt-1 text-xs text-muted">
                  {Number(d.occupancy_pct) >= Number(d.alert_threshold_pct)
                    ? <span className="font-medium text-bad-ink">Over the alert threshold of {d.alert_threshold_pct}%</span>
                    : `Alert at ${d.alert_threshold_pct}%`}
                </p>
                <div className="space-y-2">
                  {shown.length === 0 && <p className="text-xs text-muted">No beds with this status.</p>}
                  {shown.map((b) => {
                    const s = statusInfo[String(b.bed_status)];
                    return (
                      <div key={String(b.bed_id)}
                        className="flex items-center justify-between rounded-lg border border-line border-l-4 bg-surface px-3 py-2 transition hover:shadow-sm"
                        style={{ borderLeftColor: s?.colour }}>
                        <div>
                          <div className="flex items-center gap-2 text-sm font-medium">
                            {b.bed_code} <Badge tone={s?.tone ?? "plain"}>{b.bed_status}</Badge>
                          </div>
                          <div className="text-xs text-muted">{b.patient_name ?? s?.about}</div>
                        </div>
                        {b.bed_status === "CLEANING" && (
                          <Button kind="plain" disabled={busy} onClick={() => run(`beds/${b.bed_id}/clean`)}>Mark clean</Button>
                        )}
                      </div>
                    );
                  })}
                </div>
              </div>
            );
          })}
        </div>
      </Card>

      <div className="grid gap-4 md:grid-cols-3">
        <Card title="1. Register a patient" role="Receptionist" note="Adds the patient to Oracle. The hospital number must be unique.">
          <form className="space-y-2" onSubmit={(e) => {
            const v = formValues(e);
            run("patients", { hospitalNumber: v.hospitalNumber, firstName: v.firstName, lastName: v.lastName,
                              dateOfBirth: v.dateOfBirth, sex: v.sex });
          }}>
            <Field label="Hospital number"><input name="hospitalNumber" required placeholder="e.g. HN-1023" className={inputStyle} /></Field>
            <div className="grid grid-cols-2 gap-2">
              <Field label="First name"><input name="firstName" required className={inputStyle} /></Field>
              <Field label="Last name"><input name="lastName" required className={inputStyle} /></Field>
            </div>
            <Field label="Date of birth" hint="The age decides which departments are allowed.">
              <input name="dateOfBirth" type="date" required className={inputStyle} />
            </Field>
            <Field label="Sex">
              <select name="sex" className={inputStyle} defaultValue="UNKNOWN">
                <option>FEMALE</option><option>MALE</option><option>OTHER</option><option>UNKNOWN</option>
              </select>
            </Field>
            <Button type="submit" disabled={busy}>{busy ? "Working…" : "Register"}</Button>
          </form>
        </Card>

        <Card title="2. Ask for a bed" role="Receptionist" note="The request waits below until a nurse approves it.">
          <form className="space-y-2" onSubmit={(e) => {
            const v = formValues(e);
            run("requests", { patientId: Number(v.patientId), departmentId: Number(v.departmentId), priority: v.priority });
          }}>
            <Field label="Patient"><select name="patientId" className={inputStyle}>{patientOptions}</select></Field>
            <Field label="Department"><select name="departmentId" className={inputStyle}>{departmentOptions}</select></Field>
            <Field label="Priority">
              <select name="priority" className={inputStyle}>
                <option>ROUTINE</option><option>URGENT</option><option>EMERGENCY</option>
              </select>
            </Field>
            <Button type="submit" disabled={busy}>{busy ? "Working…" : "Send request"}</Button>
          </form>
        </Card>

        <Card title="3. Admit directly" role="Nurse" note="Oracle picks a free bed and checks the patient's age fits the department.">
          <form className="space-y-2" onSubmit={(e) => {
            const v = formValues(e);
            run("admissions", { patientId: Number(v.patientId), departmentId: Number(v.departmentId) });
          }}>
            <Field label="Patient"><select name="patientId" className={inputStyle}>{patientOptions}</select></Field>
            <Field label="Department" hint="Try an adult into Paediatrics to see the trigger refuse it.">
              <select name="departmentId" className={inputStyle}>{departmentOptions}</select>
            </Field>
            <Button type="submit" disabled={busy}>{busy ? "Working…" : "Admit"}</Button>
          </form>
        </Card>
      </div>

      <Card title="Waiting requests" role="Nurse" note="Approve (admits the patient to a free bed) or reject with a reason.">
        {pending.length === 0 ? <Empty>No waiting requests. A receptionist can send one with form 2 above.</Empty> : (
          <div className="space-y-2">
            {pending.map((r) => (
              <div key={String(r.request_id)} className="flex flex-wrap items-center gap-2 rounded-lg border border-line px-3 py-2 text-sm">
                <span className="mr-auto">
                  <span className="text-muted">#{r.request_id}</span> <strong>{r.patient_name}</strong> → {r.department_name}{" "}
                  <Badge tone={r.priority_level === "EMERGENCY" ? "bad" : r.priority_level === "URGENT" ? "warn" : "plain"}>{r.priority_level}</Badge>
                  <span className="block text-xs text-muted">asked {format(r.requested_at)}</span>
                </span>
                <Button disabled={busy} onClick={() => run(`requests/${r.request_id}/approve`)}>Approve</Button>
                <Button kind="danger" disabled={busy} onClick={() => {
                  const reason = window.prompt("Why is this request rejected?");
                  if (reason !== null) run(`requests/${r.request_id}/reject`, { reason });
                }}>Reject</Button>
              </div>
            ))}
          </div>
        )}
      </Card>

      <Card title="Patients in a bed now" role="Doctor · Nurse" note="Doctor: recommend discharge. Nurse: discharge (the bed goes to CLEANING).">
        {active.length === 0 ? <Empty>No patient is admitted.</Empty> : (
          <div className="space-y-2">
            {active.map((a) => (
              <div key={String(a.admission_id)} className="flex flex-wrap items-center gap-2 rounded-lg border border-line px-3 py-2 text-sm">
                <span className="mr-auto">
                  <span className="text-muted">#{a.admission_id}</span> <strong>{a.patient_name}</strong> · {a.department_name} bed {a.bed_code}
                  <span className="block text-xs text-muted">since {format(a.admitted_at)}</span>
                  {a.notes && <span className="block text-xs text-muted">Doctor's note: {a.notes}</span>}
                </span>
                <Button kind="plain" disabled={busy} onClick={() => {
                  const note = window.prompt("Doctor's note for the discharge:");
                  if (note !== null) run(`admissions/${a.admission_id}/recommend`, { note });
                }}>Recommend discharge</Button>
                <Button disabled={busy} onClick={() => run(`admissions/${a.admission_id}/discharge`)}>Discharge</Button>
              </div>
            ))}
          </div>
        )}
      </Card>

      <Card title="Patients" note="Everyone registered in Oracle.">
        <Table search rows={patients} columns={[["patient_id", "ID"], ["hospital_number", "Hospital no."], ["first_name", "First name"],
          ["last_name", "Last name"], ["age", "Age"], ["sex", "Sex"]]} />
      </Card>
    </div>
  );
}
