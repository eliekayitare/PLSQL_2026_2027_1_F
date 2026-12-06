// Administrator work: users (activate / deactivate), alert thresholds, alerts and the audit log.
import { Badge, Button, Card, HowItWorks, ResultBox, StatTile, Table, useAction, useData } from "../ui";

export default function AdminPage({ onUsersChanged }: { onUsersChanged: () => void }) {
  const { data, reload } = useData(["users", "departments", "alerts", "audit"]);
  const { result, run, busy, clear } = useAction(() => {
    reload();
    onUsersChanged();
  });
  const users = data.users ?? [];
  const alerts = data.alerts ?? [];

  return (
    <div className="space-y-4">
      <ResultBox result={result} onClose={clear} />

      <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
        <StatTile label="Users" value={users.length} />
        <StatTile label="Active" value={users.filter((u) => u.active_flag === "Y").length} tone="text-ok-ink" />
        <StatTile label="Inactive" value={users.filter((u) => u.active_flag === "N").length} hint="Oracle refuses their actions" tone="text-bad-ink" />
        <StatTile label="Capacity alerts" value={alerts.length} hint="raised by triggers" />
      </div>

      <HowItWorks>
        <p>Only an <strong>administrator</strong> can change users and thresholds; Oracle checks this, not the web page.</p>
        <p>Deactivate a user, then choose that user at the top and try any action: Oracle answers <code>ORA-20020</code>.</p>
        <p>Lower a threshold below a department's current occupancy and admit one patient: the trigger raises a HIGH_OCCUPANCY alert.</p>
        <p>Every action appears in the audit log below with the user and the exact time.</p>
      </HowItWorks>

      <div className="grid gap-4 md:grid-cols-2">
        <Card title="Users" role="Administrator" note="An inactive user can no longer do anything: Oracle refuses every action (ORA-20020).">
          <div className="space-y-2">
            {users.map((u) => (
              <div key={String(u.user_id)} className="flex items-center gap-2 rounded-lg border border-line px-3 py-2 text-sm">
                <span className="mr-auto flex flex-wrap items-center gap-2">
                  <strong>{u.username}</strong> <Badge tone="plain">{u.roles}</Badge>
                  {u.active_flag === "Y" ? <Badge tone="ok">✓ active</Badge> : <Badge tone="bad">✕ inactive</Badge>}
                </span>
                {u.active_flag === "Y"
                  ? <Button kind="danger" disabled={busy} onClick={() => run(`users/${u.user_id}/active`, { active: false })}>Deactivate</Button>
                  : <Button disabled={busy} onClick={() => run(`users/${u.user_id}/active`, { active: true })}>Activate</Button>}
              </div>
            ))}
          </div>
        </Card>

        <Card title="Alert thresholds" role="Administrator" note="A HIGH_OCCUPANCY alert is created automatically (trigger) when a department reaches its threshold.">
          <div className="space-y-2">
            {(data.departments ?? []).map((d) => (
              <form key={String(d.department_id)} className="flex items-center gap-2 rounded-lg border border-line px-3 py-2 text-sm"
                onSubmit={(e) => {
                  e.preventDefault();
                  const value = new FormData(e.currentTarget).get("threshold");
                  run(`departments/${d.department_id}/threshold`, { threshold: Number(value) });
                }}>
                <span className="mr-auto">
                  <strong>{d.department_name}</strong>
                  <span className="block text-xs text-muted">now {d.occupancy_pct}% occupied</span>
                </span>
                <input name="threshold" type="number" min={1} max={100} defaultValue={String(d.alert_threshold_pct)}
                  className="w-20 rounded-lg border border-line bg-surface px-2 py-1 text-right tabular-nums text-ink" />
                <span>%</span>
                <Button type="submit" kind="plain" disabled={busy}>Save</Button>
              </form>
            ))}
          </div>
        </Card>
      </div>

      <Card title="Capacity alerts" note="Created by the triggers trg_high_occupancy_alert and trg_forecast_capacity_alert.">
        <Table search rows={alerts} columns={[["alert_id", "ID"], ["created_at", "Created"], ["department_name", "Department"],
          ["alert_type", "Type"], ["alert_status", "Status"], ["alert_message", "Message"]]} />
      </Card>

      <Card title="Audit log" note="Every important action, with the user who did it and the exact time (latest first).">
        <Table search rows={data.audit ?? []} columns={[["action_at", "Time"], ["username", "User"], ["action_name", "Action"],
          ["entity_name", "Table"], ["entity_id", "Row ID"], ["details", "Details"]]} />
      </Card>
    </div>
  );
}
