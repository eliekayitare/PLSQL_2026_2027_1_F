import type { ButtonHTMLAttributes, ReactNode } from 'react'
import { STAGES, type Application } from '../lib/store'

export const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/
export const PHONE_RE = /^\+?[0-9\s-]{8,16}$/

export function Field({ label, error, hint, children }: { label: string; error?: string; hint?: string; children: ReactNode }) {
  return (
    <label className="block">
      <span className="mb-1.5 flex items-baseline justify-between gap-2 font-mono text-[11px] uppercase tracking-wider text-muted">
        {label}
        {hint && <span className="normal-case tracking-normal">{hint}</span>}
      </span>
      {children}
      {error && <span role="alert" className="mt-1.5 block text-xs font-medium text-primary">↳ {error}</span>}
    </label>
  )
}

export const inputCls = (err?: string) =>
  `w-full border bg-white px-3.5 py-2.5 text-[15px] outline-none transition placeholder:text-[#a5a39d] focus:border-foreground focus:ring-2 focus:ring-foreground/10 ${err ? 'border-primary' : 'border-border'}`

export function Button({ variant = 'primary', className = '', ...p }: ButtonHTMLAttributes<HTMLButtonElement> & { variant?: 'primary' | 'ghost' | 'dark' | 'quiet' }) {
  const v = {
    primary: 'bg-primary text-white hover:bg-primary-dark',
    dark: 'bg-foreground text-white hover:bg-black',
    ghost: 'border border-foreground/80 hover:bg-foreground hover:text-white',
    quiet: 'border border-border bg-white hover:border-foreground',
  }[variant]
  return <button {...p} className={`inline-flex items-center justify-center gap-2 px-5 py-2.5 text-sm font-semibold transition focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-foreground disabled:cursor-not-allowed disabled:opacity-40 ${v} ${className}`} />
}

export function Modal({ title, eyebrow, onClose, children, wide }: { title: string; eyebrow: string; onClose: () => void; children: ReactNode; wide?: boolean }) {
  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center bg-foreground/50 backdrop-blur-sm sm:items-center sm:p-6" onMouseDown={onClose}>
      <div role="dialog" aria-modal="true" aria-label={title} onMouseDown={(e) => e.stopPropagation()} className={`max-h-[92vh] w-full overflow-y-auto bg-background shadow-2xl ${wide ? 'max-w-2xl' : 'max-w-xl'}`}>
        <div className="sticky top-0 z-10 flex items-start justify-between border-b border-foreground bg-background px-6 py-5">
          <div>
            <p className="font-mono text-[11px] uppercase tracking-wider text-primary">{eyebrow}</p>
            <h2 className="mt-1 text-2xl font-semibold tracking-tight">{title}</h2>
          </div>
          <button onClick={onClose} aria-label="Close" className="-mr-2 p-2 text-2xl leading-none hover:text-primary">×</button>
        </div>
        <div className="px-6 py-6">{children}</div>
      </div>
    </div>
  )
}

export function Alert({ children, tone = 'error' }: { children: ReactNode; tone?: 'error' | 'ok' | 'info' }) {
  const t = { error: 'border-primary bg-primary/5 text-primary-dark', ok: 'border-ok bg-ok/5 text-ok', info: 'border-foreground bg-white text-foreground' }[tone]
  return <p role={tone === 'error' ? 'alert' : 'status'} className={`border-l-2 px-3 py-2 text-sm ${t}`}>{children}</p>
}

export function PageHead({ eyebrow, title, children }: { eyebrow: string; title: string; children?: ReactNode }) {
  return (
    <div className="flex flex-wrap items-end justify-between gap-4 border-b border-foreground pb-6">
      <div>
        <p className="font-mono text-xs uppercase tracking-wider text-primary">{eyebrow}</p>
        <h1 className="mt-2 text-4xl font-semibold tracking-tight">{title}</h1>
      </div>
      {children}
    </div>
  )
}

export function StatusPill({ app }: { app: Application }) {
  const label = app.status !== 'Active' ? app.status : app.stage === 'Decision' ? app.decision! : app.stage
  const tone = app.decision === 'Hired' ? 'bg-ok text-white' : app.status !== 'Active' || app.decision === 'Not hired' ? 'bg-border text-foreground' : app.stage === 'Submitted' ? 'bg-white border border-foreground' : 'bg-foreground text-white'
  return <span className={`inline-block px-2 py-0.5 font-mono text-[11px] uppercase tracking-wider ${tone}`}>{label}</span>
}

export function StageBar({ app }: { app: Application }) {
  const i = STAGES.indexOf(app.stage)
  const dead = app.status !== 'Active'
  return (
    <div>
      <div className="flex gap-1" aria-label={`Stage ${i + 1} of ${STAGES.length}: ${app.stage}`}>
        {STAGES.map((s, k) => <span key={s} className={`h-1.5 flex-1 ${!dead && k <= i ? (app.decision === 'Hired' ? 'bg-ok' : 'bg-primary') : 'bg-border'}`} />)}
      </div>
      <div className="mt-1.5 hidden justify-between font-mono text-[10px] uppercase tracking-wider text-muted sm:flex">
        {STAGES.map((s) => <span key={s}>{s}</span>)}
      </div>
    </div>
  )
}

export function Empty({ children }: { children: ReactNode }) {
  return <p className="border border-dashed border-border py-14 text-center text-muted">{children}</p>
}
