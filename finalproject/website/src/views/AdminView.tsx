import { useMemo, useRef, useState, type FormEvent } from 'react'
import { NavLink, useParams } from 'react-router'
import { useStore, fmtTime, ROLE_LABEL, todayISO, type User } from '../lib/store'
import { download, strongPassword } from '../lib/crypto'
import { useUI } from '../lib/ui'
import { Alert, Button, EMAIL_RE, Field, inputCls, Modal, PageHead } from '../components/ui'
import NotFound from './NotFound'

type Tab = 'users' | 'audit' | 'backups' | 'compliance'
const TABS: [Tab, string][] = [['users', 'Users'], ['audit', 'Audit log'], ['backups', 'Backups'], ['compliance', 'Compliance']]
const csv = (rows: (string | number)[][]) => rows.map((r) => r.map((c) => `"${String(c).replace(/"/g, '""')}"`).join(',')).join('\n')
const kb = (n: number) => `${(n / 1024).toFixed(1)} KB`
const smallBtn = 'border border-border bg-white px-3 py-1.5 text-xs font-semibold hover:border-foreground'

export default function AdminView() {
  const store = useStore()
  const ui = useUI()
  const tab = useParams().tab as Tab
  const [creating, setCreating] = useState(false)
  const [editId, setEditId] = useState<string | null>(null)
  const [f, setF] = useState({ name: '', email: '', role: 'officer' as 'officer' | 'manager', password: '' })
  const [err, setErr] = useState<Record<string, string>>({})
  const [q, setQ] = useState('')
  const [action, setAction] = useState('')
  const [busy, setBusy] = useState(false)
  const fileRef = useRef<HTMLInputElement>(null)
  const { state } = store

  const locked = (u: User) => !!u.lockedUntil && new Date(u.lockedUntil) > new Date()
  const actor = (id: string) => (id === 'system' ? 'System' : store.userById(id)?.email ?? id)
  const toastR = (r: { ok: boolean; error?: string }, text: string) => ui.toast(r.ok ? text : r.error!, r.ok ? 'ok' : 'error')

  const openForm = (id?: string) => {
    const u = id ? store.userById(id)! : null
    setF({ name: u?.name ?? '', email: u?.email ?? '', role: (u?.role as 'officer') ?? 'officer', password: '' }); setErr({}); setEditId(id ?? null); setCreating(true)
  }
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const n: Record<string, string> = {}
    if (f.name.trim().length < 2) n.name = 'Name is required'
    if (!EMAIL_RE.test(f.email)) n.email = 'Enter a valid email'
    if (!editId && !strongPassword(f.password)) n.password = 'Use at least 4 characters'
    setErr(n); if (Object.keys(n).length) return
    setBusy(true)
    const r = editId ? store.adminUpdateUser(editId, { name: f.name.trim(), email: f.email.trim() }) : await store.adminCreateUser({ ...f, name: f.name.trim(), email: f.email.trim() })
    setBusy(false)
    if (!r.ok) return setErr({ form: r.error })
    ui.toast(editId ? 'Account updated' : `${ROLE_LABEL[f.role]} account created`); setCreating(false)
  }

  const actions = useMemo(() => [...new Set(state.audit.map((l) => l.action))].sort(), [state.audit])
  const audit = state.audit.filter((l) => (!action || l.action === action) && (!q || `${actor(l.actorId)} ${l.action} ${l.detail}`.toLowerCase().includes(q.toLowerCase())))
  const exportAudit = () => {
    download(`rwandahire-audit-${todayISO()}.csv`, csv([['Timestamp', 'Actor', 'Action', 'Detail'], ...audit.map((l) => [l.date, actor(l.actorId), l.action, l.detail])]), 'text/csv')
    store.logExport(`Audit log CSV (${audit.length} entries)`); ui.toast('Audit log exported')
  }
  const exportFull = () => { download(`rwandahire-backup-${todayISO()}.json`, JSON.stringify(state, null, 2)); store.logExport('Full data backup JSON'); ui.toast('Backup file downloaded') }
  const onImport = async (file?: File) => {
    if (!file) return
    if (!confirm(`Replace all current data with “${file.name}”? A safety snapshot is taken first.`)) return
    store.createBackup()
    toastR(store.importData(await file.text()), 'Data imported')
    if (fileRef.current) fileRef.current.value = ''
  }
  const inventory = [
    ['Personal accounts', state.users.filter((u) => u.role === 'seeker' && u.active).length, 'Name, email, password hash', 'Until account deletion'],
    ['CV profiles', state.cvs.length, 'Contact, experience, education, skills', 'Until account deletion'],
    ['Applications', state.apps.length, 'Cover letter, shared CV fields, stage history', '24 months after decision'],
    ['Staff accounts', state.users.filter((u) => u.role !== 'seeker').length, 'Name, work email', 'Employment duration'],
    ['Audit entries', state.audit.length, 'Actor, action, timestamp', 'Rolling 2,000 entries'],
  ] as const
  const cvAccess = state.audit.filter((l) => l.action === 'CV accessed')
  const regulatorReport = () => {
    const report = {
      generated: new Date().toISOString(), system: 'RwandaHire Online Job Recruitment System', controller: 'RwandaHire (demo)',
      inventory: inventory.map(([k, n, fields, retention]) => ({ category: k, records: n, fields, retention })),
      security: { passwordStorage: 'PBKDF2-SHA256, 100,000 iterations, per-user salt', mfa: 'One-time email code (5 min TTL)', lockout: '5 attempts / 15 min', sessionTimeout: '30 min idle' },
      cvAccessLog: cvAccess.map((l) => ({ at: l.date, by: actor(l.actorId), detail: l.detail })),
      erasureRequests: state.audit.filter((l) => l.action === 'Account deleted').map((l) => ({ at: l.date, detail: l.detail })),
    }
    download(`rwandahire-compliance-report-${todayISO()}.json`, JSON.stringify(report, null, 2))
    store.logExport('Regulator compliance report'); ui.toast('Compliance report generated')
  }

  if (!TABS.some(([t]) => t === tab)) return <NotFound />
  return (
    <section className="py-12">
      <PageHead eyebrow="System administrator" title={TABS.find(([t]) => t === tab)![1]}>
        {tab === 'users' && <Button onClick={() => openForm()}>+ Staff account</Button>}
        {tab === 'audit' && <Button variant="dark" onClick={exportAudit}>Export CSV</Button>}
        {tab === 'backups' && <div className="flex flex-wrap gap-2">
          <Button variant="quiet" onClick={() => fileRef.current?.click()}>Import JSON</Button>
          <Button variant="quiet" onClick={exportFull}>Download JSON</Button>
          <Button onClick={() => toastR(store.createBackup(), 'Snapshot created')}>Create snapshot</Button>
          <input ref={fileRef} type="file" accept="application/json" className="hidden" onChange={(e) => onImport(e.target.files?.[0])} />
        </div>}
        {tab === 'compliance' && <Button variant="dark" onClick={regulatorReport}>Generate regulator report</Button>}
      </PageHead>
      <nav className="mt-6 flex gap-6 overflow-x-auto border-b border-border">
        {TABS.map(([t, label]) => <NavLink key={t} to={`/admin/${t}`} className={({ isActive }) => `-mb-px whitespace-nowrap border-b-2 pb-3 text-sm font-semibold ${isActive ? 'border-primary text-foreground' : 'border-transparent text-muted hover:text-foreground'}`}>{label}</NavLink>)}
      </nav>

      {tab === 'users' && (
        <div className="mt-6 overflow-x-auto">
          <table className="w-full min-w-[820px] text-left text-sm">
            <thead className="font-mono text-[11px] uppercase tracking-wider text-muted"><tr className="border-b border-foreground">{['Name', 'Email', 'Role', 'Status', 'Last login', ''].map((h) => <th key={h} className="py-3 pr-4 font-normal">{h}</th>)}</tr></thead>
            <tbody className="divide-y divide-border">
              {state.users.map((u) => (
                <tr key={u.id} className={u.active ? '' : 'text-muted'}>
                  <td className="py-3.5 pr-4 font-semibold">{u.name}{u.company && <span className="block text-xs font-normal text-muted">{u.company}</span>}</td>
                  <td className="pr-4 font-mono text-xs">{u.email}</td>
                  <td className="pr-4">{ROLE_LABEL[u.role]}</td>
                  <td className="whitespace-nowrap pr-4">
                    <span className={`px-2 py-0.5 font-mono text-[11px] uppercase ${u.active ? 'bg-ok text-white' : 'bg-border'}`}>{u.active ? 'Active' : 'Deactivated'}</span>
                    {locked(u) && <span className="ml-1 bg-primary px-2 py-0.5 font-mono text-[11px] uppercase text-white">Locked</span>}
                  </td>
                  <td className="pr-4 font-mono text-xs text-muted">{u.lastLogin ? fmtTime(u.lastLogin) : '—'}</td>
                  <td className="whitespace-nowrap text-right">
                    {locked(u) && <button onClick={() => toastR(store.adminUpdateUser(u.id, { unlock: true }), `${u.email} unlocked`)} className={`${smallBtn} mr-2 border-primary text-primary`}>Unlock</button>}
                    <button onClick={() => openForm(u.id)} className={`${smallBtn} mr-2`}>Modify</button>
                    {u.id !== store.user!.id && <button onClick={() => toastR(store.adminUpdateUser(u.id, { active: !u.active }), u.active ? 'Account deactivated' : 'Account reactivated')} className={`${smallBtn} hover:border-primary hover:text-primary`}>{u.active ? 'Deactivate' : 'Reactivate'}</button>}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      {tab === 'audit' && <>
        <div className="mt-6 flex flex-wrap gap-3">
          <input className={`${inputCls()} max-w-sm`} placeholder="Search actor, action or detail" value={q} onChange={(e) => setQ(e.target.value)} />
          <select className={`${inputCls()} max-w-56`} value={action} onChange={(e) => setAction(e.target.value)}><option value="">All actions</option>{actions.map((a) => <option key={a}>{a}</option>)}</select>
          <span className="self-center font-mono text-xs text-muted">{audit.length} entries</span>
        </div>
        <ol className="mt-4 divide-y divide-border font-mono text-xs">
          {audit.slice(0, 300).map((l) => (
            <li key={l.id} className="grid gap-1 py-3 md:grid-cols-[150px_200px_180px_1fr]">
              <span className="text-muted">{fmtTime(l.date)}</span><span className="truncate">{actor(l.actorId)}</span><span className="font-semibold text-primary">{l.action}</span><span className="font-sans text-sm">{l.detail}</span>
            </li>
          ))}
        </ol>
      </>}

      {tab === 'backups' && <>
        <div className="mt-6"><Alert tone="info">A snapshot is taken automatically once a day (last 7 kept) and before every restore or import. Manual snapshots: last 5 kept.</Alert></div>
        <ul className="mt-6 divide-y divide-border border-y border-border">
          {store.backups.map((b) => (
            <li key={b.id} className="flex flex-wrap items-center justify-between gap-3 py-4">
              <div>
                <p className="font-semibold">{fmtTime(b.at)} <span className={`ml-2 px-2 py-0.5 font-mono text-[11px] uppercase ${b.kind === 'auto' ? 'bg-border' : 'bg-foreground text-white'}`}>{b.kind}</span></p>
                <p className="font-mono text-xs text-muted">{b.id} · {kb(b.size)}</p>
              </div>
              <div className="flex gap-2">
                <button className={smallBtn} onClick={() => download(`${b.id}.json`, b.data)}>Download</button>
                <button className={`${smallBtn} border-foreground`} onClick={() => confirm(`Restore snapshot from ${fmtTime(b.at)}? Current data is snapshotted first.`) && toastR(store.restoreBackup(b.id), 'Snapshot restored')}>Restore</button>
                <button className={`${smallBtn} hover:border-primary hover:text-primary`} onClick={() => confirm('Delete this snapshot?') && store.deleteBackup(b.id)}>Delete</button>
              </div>
            </li>
          ))}
          {!store.backups.length && <li className="py-6 text-muted">No snapshots yet.</li>}
        </ul>
      </>}

      {tab === 'compliance' && (
        <div className="mt-6 grid gap-10 lg:grid-cols-[1.3fr_1fr]">
          <div>
            <h2 className="font-semibold">Personal data inventory</h2>
            <table className="mt-3 w-full text-left text-sm">
              <thead className="font-mono text-[11px] uppercase tracking-wider text-muted"><tr className="border-b border-foreground"><th className="py-2 font-normal">Category</th><th className="text-right font-normal">Records</th><th className="pl-4 font-normal">Retention</th></tr></thead>
              <tbody className="divide-y divide-border">{inventory.map(([k, n, fields, ret]) => <tr key={k}><td className="py-3">{k}<span className="block text-xs text-muted">{fields}</span></td><td className="text-right tabular-nums">{n}</td><td className="pl-4 text-muted">{ret}</td></tr>)}</tbody>
            </table>
            <div className="mt-8 grid grid-cols-2 gap-px bg-border text-sm">
              {[['Password storage', 'PBKDF2-SHA256 · 100k'], ['Second factor', 'Email OTP · 5 min'], ['Lockout', '5 attempts · 15 min'], ['Idle timeout', '30 minutes']].map(([k, v]) => <div key={k} className="bg-card p-4"><p className="font-mono text-[11px] uppercase tracking-wider text-muted">{k}</p><p className="mt-1 font-semibold">{v}</p></div>)}
            </div>
          </div>
          <div>
            <h2 className="font-semibold">CV access log <span className="font-normal text-muted">· {cvAccess.length}</span></h2>
            <ol className="mt-3 max-h-96 divide-y divide-border overflow-y-auto border-y border-border text-sm">
              {cvAccess.map((l) => <li key={l.id} className="py-2.5"><p>{l.detail}</p><p className="font-mono text-xs text-muted">{fmtTime(l.date)} · {actor(l.actorId)}</p></li>)}
              {!cvAccess.length && <li className="py-3 text-muted">No CV has been accessed yet.</li>}
            </ol>
          </div>
        </div>
      )}

      {creating && (
        <Modal title={editId ? 'Modify account' : 'Create staff account'} eyebrow="Administrator only" onClose={() => setCreating(false)}>
          <form onSubmit={submit} noValidate className="space-y-5">
            <Field label="Full name *" error={err.name}><input className={inputCls(err.name)} value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
            <Field label="Email *" error={err.email}><input className={inputCls(err.email)} type="email" value={f.email} onChange={(e) => setF({ ...f, email: e.target.value })} /></Field>
            {!editId && <>
              <Field label="Role *"><select className={inputCls()} value={f.role} onChange={(e) => setF({ ...f, role: e.target.value as 'officer' })}><option value="officer">Recruitment officer</option><option value="manager">Hiring manager</option></select></Field>
              <Field label="Temporary password *" error={err.password}><input className={inputCls(err.password)} type="password" value={f.password} onChange={(e) => setF({ ...f, password: e.target.value })} /></Field>
            </>}
            {err.form && <Alert>{err.form}</Alert>}
            <Button disabled={busy} className="w-full py-3.5">{busy ? 'Saving…' : editId ? 'Save changes' : 'Create account'}</Button>
          </form>
        </Modal>
      )}
    </section>
  )
}
