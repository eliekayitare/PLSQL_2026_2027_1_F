import { useEffect, useState, type FormEvent } from 'react'
import { useStore, DEMO_PASSWORD, ROLE_LABEL, type Role, type User } from '../lib/store'
import { PW_RULES, randomOtp, strongPassword } from '../lib/crypto'
import { Alert, Button, EMAIL_RE, Field, inputCls, Modal } from './ui'

const DEMO: [Role, string][] = [['seeker', 'seeker@demo.io'], ['employer', 'employer@demo.io'], ['officer', 'officer@demo.io'], ['manager', 'manager@demo.io'], ['admin', 'admin@demo.io']]
const OTP_TTL = 5 * 60
const OTP_TRIES = 3

type RegData = { name: string; email: string; password: string; role: 'seeker' | 'employer'; company?: string }
type Pending = { kind: 'login'; user: User; email: string } | { kind: 'register'; data: RegData; email: string } | { kind: 'reset'; email: string }

export function PasswordRules({ value }: { value: string }) {
  return (
    <span className="mt-2 grid grid-cols-2 gap-x-4 gap-y-1 text-xs sm:grid-cols-4">
      {PW_RULES.map(([r, l]) => <span key={l} className={r.test(value) ? 'text-ok' : 'text-muted'}>{r.test(value) ? '✓' : '○'} {l}</span>)}
    </span>
  )
}

export default function AuthModal({ initialTab = 'login', onClose }: { initialTab?: 'login' | 'register'; onClose: () => void }) {
  const store = useStore()
  const [tab, setTab] = useState<'login' | 'register' | 'forgot'>(initialTab)
  const [pending, setPending] = useState<Pending | null>(null)
  const [otp, setOtp] = useState({ code: '', expires: 0, tries: 0 })
  const [code, setCode] = useState('')
  const [newPw, setNewPw] = useState({ pw: '', confirm: '', verified: false })
  const [err, setErr] = useState<Record<string, string>>({})
  const [busy, setBusy] = useState(false)
  const [tick, setTick] = useState(0)
  const [f, setF] = useState({ name: '', company: '', email: '', password: '', confirm: '', role: 'seeker' as 'seeker' | 'employer', terms: false })
  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement>) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value })
  useEffect(() => { if (!pending) return; const t = setInterval(() => setTick((x) => x + 1), 1000); return () => clearInterval(t) }, [pending])
  const secsLeft = Math.max(0, Math.round((otp.expires - Date.now()) / 1000)) + tick * 0

  const sendCode = (p: Pending) => { setOtp({ code: randomOtp(), expires: Date.now() + OTP_TTL * 1000, tries: 0 }); setPending(p); setErr({}); setCode('') }

  const login = async (e: FormEvent) => {
    e.preventDefault()
    const n: Record<string, string> = {}
    if (!EMAIL_RE.test(f.email)) n.email = 'Enter a valid email address'
    if (!f.password) n.password = 'Enter your password'
    setErr(n); if (Object.keys(n).length) return
    setBusy(true)
    const r = await store.verifyCredentials(f.email, f.password)
    setBusy(false)
    if (!r.ok) return setErr({ form: r.error })
    sendCode({ kind: 'login', user: r.user, email: r.user.email })
  }

  const register = (e: FormEvent) => {
    e.preventDefault()
    const n: Record<string, string> = {}
    if (f.name.trim().length < 2) n.name = 'Enter your full name'
    if (f.role === 'employer' && f.company.trim().length < 2) n.company = 'Company name is required'
    if (!EMAIL_RE.test(f.email)) n.email = 'Enter a valid email address'
    else if (store.emailExists(f.email)) n.email = 'An account with this email already exists'
    if (!strongPassword(f.password)) n.password = 'Use at least 4 characters'
    if (f.confirm !== f.password) n.confirm = 'Passwords do not match'
    if (!f.terms) n.terms = 'You must accept the privacy notice'
    setErr(n); if (Object.keys(n).length) return
    sendCode({ kind: 'register', email: f.email.trim(), data: { name: f.name.trim(), email: f.email.trim(), password: f.password, role: f.role, company: f.role === 'employer' ? f.company.trim() : undefined } })
  }

  const forgot = (e: FormEvent) => {
    e.preventDefault()
    if (!EMAIL_RE.test(f.email)) return setErr({ email: 'Enter a valid email address' })
    // Don't reveal whether the account exists; only send a code if it does.
    sendCode({ kind: 'reset', email: f.email.trim() })
  }

  const verify = async (e: FormEvent) => {
    e.preventDefault()
    if (Date.now() > otp.expires) return setErr({ code: 'This code has expired. Request a new one.' })
    if (otp.tries >= OTP_TRIES) return setErr({ code: 'Too many incorrect codes. Request a new one.' })
    if (!/^\d{6}$/.test(code)) return setErr({ code: 'Enter the 6-digit code' })
    if (code !== otp.code) { setOtp({ ...otp, tries: otp.tries + 1 }); return setErr({ code: `Incorrect code. ${OTP_TRIES - otp.tries - 1} attempt(s) left.` }) }
    const p = pending!
    if (p.kind === 'login') { store.startSession(p.user); return onClose() }
    if (p.kind === 'register') { setBusy(true); const r = await store.register(p.data); setBusy(false); if (!r.ok) return setErr({ code: r.error }); return onClose() }
    if (!store.emailExists(p.email)) return setErr({ code: 'No account is registered with this email.' })
    setNewPw({ pw: '', confirm: '', verified: true }); setErr({})
  }

  const savePw = async (e: FormEvent) => {
    e.preventDefault()
    if (!strongPassword(newPw.pw)) return setErr({ pw: 'Use at least 4 characters' })
    if (newPw.pw !== newPw.confirm) return setErr({ confirm: 'Passwords do not match' })
    setBusy(true); const r = await store.resetPassword(pending!.email, newPw.pw); setBusy(false)
    if (!r.ok) return setErr({ pw: r.error })
    setPending(null); setNewPw({ pw: '', confirm: '', verified: false }); setTab('login'); setF({ ...f, password: '' }); setErr({ ok: 'Password updated. Sign in with your new password.' })
  }

  if (pending && newPw.verified)
    return (
      <Modal title="Choose a new password" eyebrow="Reset password · Step 3 of 3" onClose={onClose}>
        <form onSubmit={savePw} noValidate className="space-y-5">
          <Field label="New password" error={err.pw}><input autoFocus className={inputCls(err.pw)} type="password" autoComplete="new-password" value={newPw.pw} onChange={(e) => setNewPw({ ...newPw, pw: e.target.value })} /><PasswordRules value={newPw.pw} /></Field>
          <Field label="Confirm password" error={err.confirm}><input className={inputCls(err.confirm)} type="password" autoComplete="new-password" value={newPw.confirm} onChange={(e) => setNewPw({ ...newPw, confirm: e.target.value })} /></Field>
          <Button disabled={busy} className="w-full py-3.5 text-base">{busy ? 'Saving…' : 'Update password'}</Button>
        </form>
      </Modal>
    )

  if (pending)
    return (
      <Modal title="Check your email" eyebrow={pending.kind === 'login' ? 'Sign in · Step 2 of 2' : pending.kind === 'register' ? 'Register · Verify email' : 'Reset password · Step 2 of 3'} onClose={onClose}>
        <form onSubmit={verify} noValidate className="space-y-5">
          <p className="text-[15px] text-muted">If an account exists, a 6-digit code was sent to <strong className="text-foreground">{pending.email}</strong>. It expires in <span className="font-mono text-foreground">{Math.floor(secsLeft / 60)}:{String(secsLeft % 60).padStart(2, '0')}</span>.</p>
          <div className="flex items-center justify-between border border-dashed border-border bg-white px-4 py-3 font-mono text-xs text-muted">
            <span>Simulated inbox</span><span className="text-base tracking-[0.3em] text-foreground">{otp.code}</span>
          </div>
          <Field label="Verification code" error={err.code}>
            <input className={`${inputCls(err.code)} text-center font-mono text-2xl tracking-[0.5em]`} inputMode="numeric" autoComplete="one-time-code" maxLength={6} autoFocus value={code} onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))} placeholder="000000" />
          </Field>
          <Button disabled={busy || secsLeft === 0} className="w-full py-3.5 text-base">{busy ? 'Creating account…' : 'Verify & continue'}</Button>
          <div className="flex justify-between text-sm text-muted">
            <button type="button" onClick={() => setPending(null)} className="hover:text-foreground">← Back</button>
            <button type="button" onClick={() => sendCode(pending)} className="hover:text-foreground">Resend code</button>
          </div>
        </form>
      </Modal>
    )

  return (
    <Modal title={tab === 'login' ? 'Sign in' : tab === 'register' ? 'Create an account' : 'Reset password'} eyebrow={tab === 'login' ? 'Step 1 of 2 · Credentials' : tab === 'register' ? 'Job seekers & employers' : 'Step 1 of 3'} onClose={onClose}>
      {tab !== 'forgot' && (
        <div className="mb-6 grid grid-cols-2 border border-foreground" role="tablist">
          {(['login', 'register'] as const).map((t) => (
            <button key={t} role="tab" aria-selected={tab === t} onClick={() => { setTab(t); setErr({}) }} className={`py-3 text-sm font-semibold transition ${tab === t ? 'bg-foreground text-white' : 'hover:bg-foreground/5'}`}>{t === 'login' ? 'Sign in' : 'Register'}</button>
          ))}
        </div>
      )}

      {tab === 'login' && (
        <form onSubmit={login} noValidate className="space-y-5">
          {err.ok && <Alert tone="ok">{err.ok}</Alert>}
          <Field label="Email" error={err.email}><input className={inputCls(err.email)} type="email" autoComplete="username" value={f.email} onChange={set('email')} placeholder="you@company.com" /></Field>
          <Field label="Password" error={err.password}><input className={inputCls(err.password)} type="password" autoComplete="current-password" value={f.password} onChange={set('password')} placeholder="••••••••" /></Field>
          <div className="-mt-2 text-right"><button type="button" onClick={() => { setTab('forgot'); setErr({}) }} className="text-sm text-muted underline underline-offset-2 hover:text-foreground">Forgot password?</button></div>
          {err.form && <Alert>{err.form}</Alert>}
          <Button disabled={busy} className="w-full py-3.5 text-base">{busy ? 'Verifying…' : 'Continue →'}</Button>
          <div className="border-t border-border pt-4">
            <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Demo accounts · password {DEMO_PASSWORD}</p>
            <div className="mt-2 flex flex-wrap gap-1.5">
              {DEMO.map(([r, email]) => <button type="button" key={r} onClick={() => { setF({ ...f, email, password: DEMO_PASSWORD }); setErr({}) }} className="border border-border bg-white px-2.5 py-1 text-xs hover:border-foreground">{ROLE_LABEL[r]}</button>)}
            </div>
          </div>
        </form>
      )}

      {tab === 'forgot' && (
        <form onSubmit={forgot} noValidate className="space-y-5">
          <p className="text-[15px] text-muted">Enter your account email and we’ll send a verification code to reset your password.</p>
          <Field label="Email" error={err.email}><input autoFocus className={inputCls(err.email)} type="email" autoComplete="email" value={f.email} onChange={set('email')} /></Field>
          <Button className="w-full py-3.5 text-base">Send code</Button>
          <button type="button" onClick={() => { setTab('login'); setErr({}) }} className="w-full text-sm text-muted hover:text-foreground">← Back to sign in</button>
        </form>
      )}

      {tab === 'register' && (
        <form onSubmit={register} noValidate className="space-y-5">
          <Field label="I am registering as">
            <div className="grid grid-cols-2 gap-2">
              {(['seeker', 'employer'] as const).map((r) => (
                <label key={r} className={`flex cursor-pointer items-center gap-2 border px-3 py-2.5 font-sans text-sm normal-case tracking-normal text-foreground ${f.role === r ? 'border-foreground bg-white font-semibold' : 'border-border'}`}>
                  <input type="radio" name="role" checked={f.role === r} onChange={() => setF({ ...f, role: r })} className="accent-primary" />{ROLE_LABEL[r]}
                </label>
              ))}
            </div>
          </Field>
          <div className="grid gap-5 sm:grid-cols-2">
            <Field label="Full name *" error={err.name}><input className={inputCls(err.name)} value={f.name} onChange={set('name')} autoComplete="name" /></Field>
            {f.role === 'employer'
              ? <Field label="Company *" error={err.company}><input className={inputCls(err.company)} value={f.company} onChange={set('company')} autoComplete="organization" /></Field>
              : <Field label="Email *" error={err.email}><input className={inputCls(err.email)} type="email" value={f.email} onChange={set('email')} autoComplete="email" /></Field>}
          </div>
          {f.role === 'employer' && <Field label="Work email *" error={err.email}><input className={inputCls(err.email)} type="email" value={f.email} onChange={set('email')} autoComplete="email" /></Field>}
          <Field label="Password *" error={err.password}><input className={inputCls(err.password)} type="password" value={f.password} onChange={set('password')} autoComplete="new-password" /><PasswordRules value={f.password} /></Field>
          <Field label="Confirm password *" error={err.confirm}><input className={inputCls(err.confirm)} type="password" value={f.confirm} onChange={set('confirm')} autoComplete="new-password" /></Field>
          <label className="flex gap-3 text-sm">
            <input type="checkbox" checked={f.terms} onChange={set('terms')} className="mt-0.5 size-4 accent-primary" />
            <span>I have read the privacy notice on how RwandaHire stores and shares my personal data.{err.terms && <span className="block text-xs font-medium text-primary">↳ {err.terms}</span>}</span>
          </label>
          <p className="text-xs text-muted">One role per account. Recruitment officer and hiring manager accounts are created by a system administrator.</p>
          <Button className="w-full py-3.5 text-base">Create account →</Button>
        </form>
      )}
    </Modal>
  )
}
