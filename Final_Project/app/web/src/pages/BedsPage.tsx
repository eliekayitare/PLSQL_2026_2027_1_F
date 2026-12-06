// Daily work: the bed board, patients, admission requests and admissions.
// Every button calls one PL/SQL procedure through the API; Oracle decides if it is allowed.
// Texts follow the chosen language; the values sent to Oracle (AVAILABLE, EMERGENCY, FEMALE...) stay the same.
import { useState, type FormEvent } from "react";
import type { Row } from "../api";
import { Rich, useT } from "../i18n";
import { Badge, Button, Card, Empty, Field, HowItWorks, ResultBox, StatTile, Table, format, inputStyle, useAction, useData } from "../ui";

// Bed status colours always come with the status written as text (never colour alone).
const statusInfo: Record<string, { colour: string; tone: "ok" | "accent" | "warn" | "plain" }> = {
  AVAILABLE: { colour: "#0aac23", tone: "ok" },
  OCCUPIED: { colour: "#257de0", tone: "accent" },
  CLEANING: { colour: "#fbb315", tone: "warn" },
  MAINTENANCE: { colour: "#9c9c9c", tone: "plain" },
};
// Room reminder state (from the view v_room_summary), always shown as text too.
const roomStateInfo: Record<string, { colour: string; tone: "ok" | "warn" | "bad" | "plain" }> = {
  OK: { colour: "#0aac23", tone: "ok" },
  ALMOST_FULL: { colour: "#fbb315", tone: "warn" },
  FULL: { colour: "#e5484d", tone: "bad" },
  NO_BEDS: { colour: "#9c9c9c", tone: "plain" },
};
const filters = ["ALL", "AVAILABLE", "OCCUPIED", "CLEANING"] as const;
const sexes = ["FEMALE", "MALE", "OTHER", "UNKNOWN"];
const priorities = ["ROUTINE", "URGENT", "EMERGENCY"];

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
  const { t } = useT();
  const over = pct >= threshold;
  return (
    <div className="relative mt-2 h-2.5 rounded-full bg-line" role="img" aria-label={t("beds.occupancyBar", { pct, threshold })}>
      <div className="h-full rounded-full transition-all duration-500"
        style={{ width: `${Math.min(pct, 100)}%`, background: over ? "#e5484d" : "#257de0" }} />
      <div className="absolute top-[-4px] h-[18px] w-[2px] rounded bg-ink" style={{ left: `${Math.min(threshold, 100)}%` }}
        title={t("beds.thresholdLine", { threshold })} />
    </div>
  );
}

// One bar per room: occupied, being cleaned, free (same colours as the bed statuses).
function RoomBar({ room }: { room: Row }) {
  const total = Number(room.total_beds) || 1;
  const parts = [
    [Number(room.occupied_beds), statusInfo.OCCUPIED.colour],
    [Number(room.cleaning_beds), statusInfo.CLEANING.colour],
    [Number(room.maintenance_beds), statusInfo.MAINTENANCE.colour],
    [Number(room.free_beds), statusInfo.AVAILABLE.colour],
  ] as const;
  return (
    <span className="mt-1.5 flex h-2 overflow-hidden rounded-full bg-line" aria-hidden>
      {parts.map(([n, colour], i) => n > 0 && (
        <span key={i} className="h-full transition-all duration-500" style={{ width: `${(100 * n) / total}%`, background: colour }} />
      ))}
    </span>
  );
}

export default function BedsPage() {
  const { t, tv } = useT();
  const { data, reload, loading } = useData(["departments", "rooms", "beds", "patients", "requests", "admissions"]);
  const { result, run, busy, clear } = useAction(reload);
  const [filter, setFilter] = useState<(typeof filters)[number]>("ALL");
  const [openRooms, setOpenRooms] = useState<Set<number>>(new Set());
  const toggleRoom = (id: number) =>
    setOpenRooms((current) => {
      const next = new Set(current);
      if (next.has(id)) next.delete(id); else next.add(id);
      return next;
    });
  const departments = data.departments ?? [];
  const beds = data.beds ?? [];
  const rooms = data.rooms ?? [];
  // Rooms in the reminder state: full rooms first, then the ones with the fewest free beds.
  const reminders = rooms.filter((r) => r.room_state === "FULL" || r.room_state === "ALMOST_FULL")
    .sort((a, b) => Number(a.free_beds) - Number(b.free_beds));
  const patients = data.patients ?? [];
  const pending = (data.requests ?? []).filter((r) => r.request_status === "PENDING");
  const active = (data.admissions ?? []).filter((a) => a.admission_status === "ADMITTED");
  const count = (status: string) => beds.filter((b) => b.bed_status === status).length;
  const working = t("common.working");
  const reminderText = (r: Row) => {
    const vars = { room: r.room_number, department: r.department_name, free: r.free_beds, total: r.total_beds,
                   occupied: r.occupied_beds, cleaning: r.cleaning_beds };
    if (r.room_state !== "FULL") return t("rooms.almostFull", vars);
    return t(Number(r.cleaning_beds) > 0 ? "rooms.fullCleaning" : "rooms.full", vars);
  };

  const patientOptions = patients.map((p) => (
    <option key={String(p.patient_id)} value={String(p.patient_id)}>
      {t("beds.patientOption", { name: `${p.first_name} ${p.last_name}`, number: p.hospital_number, age: p.age })}
    </option>
  ));
  const departmentOptions = departments.map((d) => (
    <option key={String(d.department_id)} value={String(d.department_id)}>{d.department_name}</option>
  ));

  if (loading) return <Empty>{t("beds.loading")}</Empty>;

  return (
    <div className="space-y-4">
      <ResultBox result={result} onClose={clear} />

      <div className="grid grid-cols-2 gap-3 md:grid-cols-5">
        <StatTile label={t("beds.tileBeds")} value={beds.length} hint={t("beds.tileBedsHint", { rooms: rooms.length, count: departments.length })} />
        <StatTile label={t("status.AVAILABLE")} value={count("AVAILABLE")} hint={t("beds.tileAvailableHint")} tone="text-ok-ink" />
        <StatTile label={t("status.OCCUPIED")} value={count("OCCUPIED")} hint={t("beds.tileOccupiedHint", { count: active.length })} tone="text-accent-text" />
        <StatTile label={t("status.CLEANING")} value={count("CLEANING")} hint={t("beds.tileCleaningHint")} tone="text-warn-ink" />
        <StatTile label={t("beds.tileWaiting")} value={pending.length} hint={t("beds.tileWaitingHint")} />
      </div>

      <HowItWorks title={t("beds.howTitle")}>
        <ol className="list-decimal space-y-1 pl-5">
          <li><Rich text={t("beds.how1")} /></li>
          <li><Rich text={t("beds.how2")} /></li>
          <li><Rich text={t("beds.how3")} /></li>
          <li><Rich text={t("beds.how4")} /></li>
          <li><Rich text={t("beds.how5")} /></li>
          <li><Rich text={t("beds.how6")} /></li>
        </ol>
        <p className="text-muted">{t("beds.howTry")}</p>
      </HowItWorks>

      <Card title={t("rooms.remindersTitle")} note={t("rooms.remindersNote")}>
        {reminders.length === 0 ? <Empty>{t("rooms.noReminders")}</Empty> : (
          <ul className="space-y-2">
            {reminders.map((r) => {
              const full = r.room_state === "FULL";
              return (
                <li key={String(r.room_id)} role="alert"
                  className={`flex flex-wrap items-start gap-2 rounded-lg border px-3 py-2 text-sm ${
                    full ? "border-bad-line bg-bad-bg text-bad-ink" : "border-warn-line bg-warn-bg text-warn-ink"}`}>
                  <span aria-hidden>{full ? "⛔" : "⚠️"}</span>
                  <span className="mr-auto">{reminderText(r)}</span>
                  {r.open_alert_id && <span className="text-xs opacity-80">{t("rooms.alertNo", { id: r.open_alert_id })}</span>}
                </li>
              );
            })}
          </ul>
        )}
      </Card>

      <Card title={t("beds.board")} note={t("beds.boardNote")}
        right={
          <div className="flex flex-wrap gap-1" role="group" aria-label={t("beds.showBeds")}>
            {filters.map((f) => (
              <button key={f} onClick={() => setFilter(f)}
                className={`rounded-full px-3 py-1 text-xs font-medium transition ${
                  filter === f ? "bg-accent text-white" : "bg-surface-2 text-ink hover:bg-line"}`}>
                {f === "ALL" ? t("beds.filterAll", { count: beds.length }) : t("beds.filterOne", { status: tv("status", f), count: count(f) })}
              </button>
            ))}
          </div>
        }>
        <p className="mb-3 rounded-lg bg-surface-2 px-3 py-2 text-xs text-muted">{t("rooms.source")}</p>
        <div className="mb-3 flex flex-wrap gap-3 text-xs text-muted">
          {Object.entries(statusInfo).map(([status, s]) => (
            <span key={status} className="flex items-center gap-1.5">
              <span className="h-2.5 w-2.5 rounded-full" style={{ background: s.colour }} />
              <strong className="text-ink">{tv("status", status)}</strong> {tv("statusAbout", status)}
            </span>
          ))}
        </div>
        <div className="space-y-4">
          {departments.map((d) => {
            const threshold = d.alert_threshold_pct;
            const deptRooms = rooms.filter((r) => r.department_id === d.department_id);
            return (
              <section key={String(d.department_id)} className="rounded-xl bg-surface-2 p-3">
                <div className="flex flex-wrap items-baseline justify-between gap-2">
                  <h3 className="font-semibold">{d.department_name}
                    <span className="ml-2 text-xs font-normal text-muted">
                      {t("rooms.count", { rooms: deptRooms.length, beds: d.total_beds, free: d.available_beds })}
                    </span>
                  </h3>
                  <span className="text-sm tabular-nums text-muted">{d.occupied_beds}/{d.total_beds} · {d.occupancy_pct ?? 0}%</span>
                </div>
                <OccupancyBar pct={Number(d.occupancy_pct ?? 0)} threshold={Number(threshold)} />
                <p className="mb-3 mt-1 text-xs text-muted">
                  {Number(d.occupancy_pct ?? 0) >= Number(threshold)
                    ? <span className="font-medium text-bad-ink">{t("beds.overThreshold", { threshold })}</span>
                    : t("beds.alertAt", { threshold })}
                </p>
                <div className="grid gap-2 sm:grid-cols-2 lg:grid-cols-4">
                  {deptRooms.map((r) => {
                    const st = roomStateInfo[String(r.room_state)] ?? roomStateInfo.NO_BEDS;
                    const roomBeds = beds.filter((b) => b.room_id === r.room_id);
                    const matching = roomBeds.filter((b) => filter === "ALL" || b.bed_status === filter);
                    const isOpen = openRooms.has(Number(r.room_id)) || (filter !== "ALL" && matching.length > 0);
                    return (
                      <div key={String(r.room_id)}
                        className={`self-start rounded-lg border border-line border-l-4 bg-surface p-2.5 transition hover:shadow-sm ${
                          filter !== "ALL" && matching.length === 0 ? "opacity-50" : ""}`}
                        style={{ borderLeftColor: st.colour }} title={t("rooms.reminderAt", { n: r.low_beds_threshold })}>
                        <button className="w-full text-left" aria-expanded={isOpen} onClick={() => toggleRoom(Number(r.room_id))}>
                          <span className="flex items-center justify-between gap-2">
                            <span className="font-medium">{r.room_number}</span>
                            <Badge tone={st.tone}>{tv("roomState", r.room_state)}</Badge>
                          </span>
                          <span className="mt-0.5 block text-xs text-muted">
                            {tv("roomType", r.room_type)} · {t("rooms.freeOf", { free: r.free_beds, total: r.total_beds })}
                          </span>
                          <RoomBar room={r} />
                          <span className="mt-1 flex justify-between text-[11px] text-muted">
                            <span>{t("rooms.detail", { occupied: r.occupied_beds, cleaning: r.cleaning_beds })}</span>
                            <span aria-hidden>{isOpen ? "▴" : "▾"}</span>
                          </span>
                        </button>
                        {isOpen && (
                          <div className="mt-2 space-y-1.5 border-t border-line pt-2">
                            {matching.length === 0 && <p className="text-xs text-muted">{t("rooms.noneMatch")}</p>}
                            {matching.map((b) => {
                              const s = statusInfo[String(b.bed_status)];
                              return (
                                <div key={String(b.bed_id)} className="flex items-center justify-between gap-2 text-xs">
                                  <span className="min-w-0">
                                    <span className="flex items-center gap-1.5 font-medium">
                                      <span className="h-2 w-2 shrink-0 rounded-full" style={{ background: s?.colour }} />
                                      {b.bed_code} <Badge tone={s?.tone ?? "plain"}>{tv("status", b.bed_status)}</Badge>
                                    </span>
                                    {b.patient_name && <span className="block truncate text-muted">{b.patient_name}</span>}
                                  </span>
                                  {b.bed_status === "CLEANING" && (
                                    <Button kind="plain" disabled={busy}
                                      onClick={() => run(`beds/${b.bed_id}/clean`, {}, () => t("ok.clean", { id: b.bed_code }))}>
                                      {t("beds.markClean")}
                                    </Button>
                                  )}
                                </div>
                              );
                            })}
                          </div>
                        )}
                      </div>
                    );
                  })}
                </div>
              </section>
            );
          })}
        </div>
      </Card>

      <div className="grid gap-4 md:grid-cols-3">
        <Card title={t("beds.registerTitle")} role={tv("role", "RECEPTIONIST")} note={t("beds.registerNote")}>
          <form className="space-y-2" onSubmit={(e) => {
            const v = formValues(e);
            run("patients", { hospitalNumber: v.hospitalNumber, firstName: v.firstName, lastName: v.lastName,
                              dateOfBirth: v.dateOfBirth, sex: v.sex }, (id) => t("ok.patient", { id }));
          }}>
            <Field label={t("beds.hospitalNumber")}>
              <input name="hospitalNumber" required placeholder={t("beds.hospitalNumberExample")} className={inputStyle} />
            </Field>
            <div className="grid grid-cols-2 gap-2">
              <Field label={t("beds.firstName")}><input name="firstName" required className={inputStyle} /></Field>
              <Field label={t("beds.lastName")}><input name="lastName" required className={inputStyle} /></Field>
            </div>
            <Field label={t("beds.dateOfBirth")} hint={t("beds.dateOfBirthHint")}>
              <input name="dateOfBirth" type="date" required className={inputStyle} />
            </Field>
            <Field label={t("beds.sex")}>
              <select name="sex" className={inputStyle} defaultValue="UNKNOWN">
                {sexes.map((s) => <option key={s} value={s}>{tv("sex", s)}</option>)}
              </select>
            </Field>
            <Button type="submit" disabled={busy}>{busy ? working : t("beds.register")}</Button>
          </form>
        </Card>

        <Card title={t("beds.requestTitle")} role={tv("role", "RECEPTIONIST")} note={t("beds.requestNote")}>
          <form className="space-y-2" onSubmit={(e) => {
            const v = formValues(e);
            run("requests", { patientId: Number(v.patientId), departmentId: Number(v.departmentId), priority: v.priority },
              (id) => t("ok.request", { id }));
          }}>
            <Field label={t("beds.patient")}><select name="patientId" className={inputStyle}>{patientOptions}</select></Field>
            <Field label={t("beds.department")}><select name="departmentId" className={inputStyle}>{departmentOptions}</select></Field>
            <Field label={t("beds.priority")}>
              <select name="priority" className={inputStyle}>
                {priorities.map((p) => <option key={p} value={p}>{tv("priority", p)}</option>)}
              </select>
            </Field>
            <Button type="submit" disabled={busy}>{busy ? working : t("beds.sendRequest")}</Button>
          </form>
        </Card>

        <Card title={t("beds.admitTitle")} role={tv("role", "NURSE")} note={t("beds.admitNote")}>
          <form className="space-y-2" onSubmit={(e) => {
            const v = formValues(e);
            run("admissions", { patientId: Number(v.patientId), departmentId: Number(v.departmentId) },
              (id) => t("ok.admitted", { id }));
          }}>
            <Field label={t("beds.patient")}><select name="patientId" className={inputStyle}>{patientOptions}</select></Field>
            <Field label={t("beds.department")} hint={t("beds.admitHint")}>
              <select name="departmentId" className={inputStyle}>{departmentOptions}</select>
            </Field>
            <Button type="submit" disabled={busy}>{busy ? working : t("beds.admit")}</Button>
          </form>
        </Card>
      </div>

      <Card title={t("beds.waitingTitle")} role={tv("role", "NURSE")} note={t("beds.waitingNote")}>
        {pending.length === 0 ? <Empty>{t("beds.noWaiting")}</Empty> : (
          <div className="space-y-2">
            {pending.map((r) => (
              <div key={String(r.request_id)} className="flex flex-wrap items-center gap-2 rounded-lg border border-line px-3 py-2 text-sm">
                <span className="mr-auto">
                  <span className="text-muted">#{r.request_id}</span> <strong>{r.patient_name}</strong> → {r.department_name}{" "}
                  <Badge tone={r.priority_level === "EMERGENCY" ? "bad" : r.priority_level === "URGENT" ? "warn" : "plain"}>
                    {tv("priority", r.priority_level)}
                  </Badge>
                  <span className="block text-xs text-muted">{t("beds.asked", { time: format(r.requested_at) })}</span>
                </span>
                <Button disabled={busy}
                  onClick={() => run(`requests/${r.request_id}/approve`, {}, (id) => t("ok.approved", { id }))}>
                  {t("beds.approve")}
                </Button>
                <Button kind="danger" disabled={busy} onClick={() => {
                  const reason = window.prompt(t("beds.rejectPrompt"));
                  if (reason !== null) run(`requests/${r.request_id}/reject`, { reason }, () => t("ok.rejected", { id: r.request_id }));
                }}>{t("beds.reject")}</Button>
              </div>
            ))}
          </div>
        )}
      </Card>

      <Card title={t("beds.inBedTitle")} role={t("beds.inBedRoles")} note={t("beds.inBedNote")}>
        {active.length === 0 ? <Empty>{t("beds.noneAdmitted")}</Empty> : (
          <div className="space-y-2">
            {active.map((a) => (
              <div key={String(a.admission_id)} className="flex flex-wrap items-center gap-2 rounded-lg border border-line px-3 py-2 text-sm">
                <span className="mr-auto">
                  <span className="text-muted">#{a.admission_id}</span> <strong>{a.patient_name}</strong> ·{" "}
                  {t("beds.inBed", { department: a.department_name, bed: a.bed_code })}
                  <span className="block text-xs text-muted">{t("beds.since", { time: format(a.admitted_at) })}</span>
                  {a.notes && <span className="block text-xs text-muted">{t("beds.doctorNote", { note: a.notes })}</span>}
                </span>
                <Button kind="plain" disabled={busy} onClick={() => {
                  const note = window.prompt(t("beds.notePrompt"));
                  if (note !== null) run(`admissions/${a.admission_id}/recommend`, { note }, () => t("ok.recommended", { id: a.admission_id }));
                }}>{t("beds.recommend")}</Button>
                <Button disabled={busy}
                  onClick={() => run(`admissions/${a.admission_id}/discharge`, {}, () => t("ok.discharged", { id: a.admission_id }))}>
                  {t("beds.discharge")}
                </Button>
              </div>
            ))}
          </div>
        )}
      </Card>

      <Card title={t("beds.patientsTitle")} note={t("beds.patientsNote")}>
        <Table search rows={patients.map((p) => ({ ...p, sex: tv("sex", p.sex) }))}
          columns={[["patient_id", t("beds.colId")], ["hospital_number", t("beds.colHospitalNo")], ["first_name", t("beds.firstName")],
            ["last_name", t("beds.lastName")], ["age", t("beds.colAge")], ["sex", t("beds.sex")]]} />
      </Card>
    </div>
  );
}
