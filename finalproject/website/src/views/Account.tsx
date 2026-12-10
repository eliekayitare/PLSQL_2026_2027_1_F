import { useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router'
import { useStore, fmtTime, ROLE_LABEL } from '../lib/store'
import { download, strongPassword } from '../lib/crypto'
import { useUI } from '../lib/ui'
import { PasswordRules } from '../components/AuthModal'
import { Button, Field, inputCls, PageHead } from '../components/ui'

export default function Account() {
  const store = useStore()
  const ui = useUI()
  const navigate = useNavigate()
  const u = store.user!
  const [name, setName] = useState(u.name)
  const [pw, setPw] = useState({ current: '', next: '', confirm: '' })
  const [err, setErr] = useState<Record<string, string>>({})
  const [busy, setBusy] = useState(false)

  const saveName = (e: FormEvent) => {
    e.preventDefault()
    if (name.trim().length < 2) return setErr({ name: 'Name is required' })
    store.updateProfile(name.trim()); setErr({}); ui.toast('Profile updated')
  }
  const changePw = async (e: FormEvent) => {
    e.preventDefault()
    const n: Record<string, string> = {}
    if (!pw.current) n.current = 'Enter your current password'
    if (!strongPassword(pw.next)) n.next = 'Use at least 4 characters'
    else if (pw.next === pw.current) n.next = 'New password must differ from the current one'
    if (pw.confirm !== pw.next) n.confirm = 'Passwords do not match'
    setErr(n); if (Object.keys(n).length) return
    setBusy(true); const r = await store.changePassword(pw.current, pw.next); setBusy(false)
    if (!r.ok) return setErr({ current: r.error })
    setPw({ current: '', next: '', confirm: '' }); ui.toast('Password changed')
  }
  const exportData = () => { download(`rwandahire-my-data-${new Date().toISOString().slice(0, 10)}.json`, store.exportMyData()); ui.toast('Your data export has been downloaded') }
  const erase = () => {
    if (prompt('This permanently erases your CV and personal data and withdraws open applications. Type DELETE to confirm.') !== 'DELETE') return
    const r = store.deleteMyAccount()
    if (r.ok) { navigate('/'); ui.toast('Your account and personal data have been erased', 'info') } else ui.toast(r.error, 'error')
  }
  const myLogins = store.state.audit.filter((l) => l.actorId === u.id && /Login|Failed login|Account locked|Password/.test(l.action)).slice(0, 6)

  return (
    <section className="py-12">
      <PageHead eyebrow={ROLE_LABEL[u.role]} title="Account & security" />
      <div className="mt-8 grid gap-10 lg:grid-cols-2">
        <div className="space-y-10">
          <form onSubmit={saveName} noValidate className="space-y-4">
            <h2 className="text-lg font-semibold">Profile</h2>
            <Field label="Full name" error={err.name}><input className={inputCls(err.name)} value={name} onChange={(e) => setName(e.target.value)} /></Field>
            <Field label="Email" hint="Contact an administrator to change"><input className={`${inputCls()} bg-background text-muted`} value={u.email} readOnly /></Field>
            {u.company && <Field label="Company"><input className={`${inputCls()} bg-background text-muted`} value={u.company} readOnly /></Field>}
            <Button variant="dark">Save profile</Button>
          </form>
          <form onSubmit={changePw} noValidate className="space-y-4 border-t border-border pt-8">
            <h2 className="text-lg font-semibold">Change password</h2>
            <Field label="Current password" error={err.current}><input type="password" autoComplete="current-password" className={inputCls(err.current)} value={pw.current} onChange={(e) => setPw({ ...pw, current: e.target.value })} /></Field>
            <Field label="New password" error={err.next}><input type="password" autoComplete="new-password" className={inputCls(err.next)} value={pw.next} onChange={(e) => setPw({ ...pw, next: e.target.value })} /><PasswordRules value={pw.next} /></Field>
            <Field label="Confirm new password" error={err.confirm}><input type="password" autoComplete="new-password" className={inputCls(err.confirm)} value={pw.confirm} onChange={(e) => setPw({ ...pw, confirm: e.target.value })} /></Field>
            <Button disabled={busy} variant="dark">{busy ? 'Updating…' : 'Update password'}</Button>
          </form>
        </div>
        <div className="space-y-10">
          <div>
            <h2 className="text-lg font-semibold">Recent security activity</h2>
            <ul className="mt-3 divide-y divide-border border-y border-border text-sm">
              {myLogins.map((l) => <li key={l.id} className="flex justify-between gap-4 py-2.5"><span className={l.action !== 'Login' ? 'text-primary' : ''}>{l.action}</span><span className="font-mono text-xs text-muted">{fmtTime(l.date)}</span></li>)}
              {!myLogins.length && <li className="py-3 text-muted">No recent activity.</li>}
            </ul>
            <p className="mt-2 text-xs text-muted">Passwords are stored as salted PBKDF2-SHA256 hashes. Sessions end after 30 minutes of inactivity.</p>
          </div>
          <div className="border border-foreground bg-card p-6">
            <h2 className="text-lg font-semibold">Your data</h2>
            <p className="mt-2 text-sm text-muted">Download everything RwandaHire holds about you in a machine-readable format (right of access & portability).</p>
            <Button variant="quiet" onClick={exportData} className="mt-4">Download my data (.json)</Button>
            {u.role === 'seeker' && <>
              <div className="my-6 border-t border-border" />
              <h3 className="font-semibold text-primary">Delete account</h3>
              <p className="mt-2 text-sm text-muted">Erases your CV and personal details and withdraws open applications. Anonymised records remain for recruitment statistics.</p>
              <Button variant="ghost" onClick={erase} className="mt-4 border-primary text-primary hover:border-primary hover:bg-primary">Erase my account</Button>
            </>}
          </div>
        </div>
      </div>
    </section>
  )
}
