import { useCallback, useEffect, useRef, useState } from 'react'
import { Link, NavLink, Outlet, useLocation, useNavigate } from 'react-router'
import { useStore, fmtTime, ROLE_LABEL, SESSION_MINUTES, type Job, type Role } from './lib/store'
import { UICtx, type Toast, type UI } from './lib/ui'
import AuthModal from './components/AuthModal'
import ApplyModal from './components/ApplyModal'
import AiChat from './components/AiChat'
import { Button, Modal } from './components/ui'

const NAV: { to: string; label: string; roles: (Role | 'guest')[] }[] = [
  { to: '/', label: 'Vacancies', roles: ['guest', 'seeker', 'employer', 'officer', 'manager'] },
  { to: '/applications', label: 'My applications', roles: ['seeker'] },
  { to: '/cv', label: 'My CV', roles: ['seeker'] },
  { to: '/vacancies', label: 'My vacancies', roles: ['employer'] },
  { to: '/queue', label: 'Screening', roles: ['officer'] },
  { to: '/decisions', label: 'Decisions', roles: ['manager'] },
  { to: '/admin/users', label: 'Administration', roles: ['admin'] },
  { to: '/reports', label: 'Reports', roles: ['employer', 'officer', 'manager', 'admin'] },
]
const HOME: Record<Role, string> = { seeker: '/', employer: '/vacancies', officer: '/queue', manager: '/decisions', admin: '/admin/users' }
const WARN_SECONDS = 120

function Notifications() {
  const store = useStore()
  const [open, setOpen] = useState(false)
  const ref = useRef<HTMLDivElement>(null)
  const mine = store.state.notices.filter((n) => n.userId === store.user!.id)
  const unread = mine.filter((n) => !n.read).length
  useEffect(() => {
    if (!open) return
    const h = (e: MouseEvent) => { if (!ref.current?.contains(e.target as Node)) setOpen(false) }
    document.addEventListener('mousedown', h)
    return () => document.removeEventListener('mousedown', h)
  }, [open])
  return (
    <div className="relative" ref={ref}>
      <button onClick={() => { setOpen(!open); if (!open && unread) store.markNoticesRead() }} aria-expanded={open} aria-label={`Notifications, ${unread} unread`} className="relative grid size-10 place-items-center border border-border bg-white hover:border-foreground">
        <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8"><path d="M6 8a6 6 0 1 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.94 1.94 0 0 0 3.4 0" /></svg>
        {unread > 0 && <span className="absolute -right-1.5 -top-1.5 grid min-w-5 place-items-center bg-primary px-1 font-mono text-[10px] text-white">{unread}</span>}
      </button>
      {open && (
        <div className="absolute right-0 top-12 z-50 w-[min(380px,90vw)] border border-foreground bg-background shadow-xl">
          <p className="border-b border-border px-4 py-3 font-mono text-[11px] uppercase tracking-wider text-muted">Notifications · {mine.length}</p>
          <ul className="max-h-96 divide-y divide-border overflow-y-auto">
            {mine.slice(0, 30).map((n) => (
              <li key={n.id}>
                {n.link ? <Link to={n.link} onClick={() => setOpen(false)} className="block px-4 py-3 text-sm hover:bg-white">{n.text}<p className="mt-1 font-mono text-[10px] text-muted">{fmtTime(n.date)} · view →</p></Link>
                  : <div className="px-4 py-3 text-sm">{n.text}<p className="mt-1 font-mono text-[10px] text-muted">{fmtTime(n.date)}</p></div>}
              </li>
            ))}
            {!mine.length && <li className="px-4 py-8 text-center text-sm text-muted">You’re all caught up.</li>}
          </ul>
        </div>
      )}
    </div>
  )
}

/** NFR-SEC: sign out after SESSION_MINUTES of inactivity, with a countdown warning. */
function useIdleTimeout(onExpire: () => void) {
  const store = useStore()
  const [remaining, setRemaining] = useState<number | null>(null)
  const last = useRef(0)
  useEffect(() => {
    if (!store.user) return
    const bump = () => { if (Date.now() - last.current > 15_000) { last.current = Date.now(); store.touch() } }
    const evs = ['mousedown', 'keydown', 'scroll', 'touchstart']
    evs.forEach((e) => window.addEventListener(e, bump, { passive: true }))
    return () => evs.forEach((e) => window.removeEventListener(e, bump))
  }, [store.user?.id]) // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    if (!store.user) { setRemaining(null); return }
    const t = setInterval(() => {
      const left = Math.round((store.sessionLastActive + SESSION_MINUTES * 6e4 - Date.now()) / 1000)
      if (left <= 0) { onExpire(); setRemaining(null) } else setRemaining(left <= WARN_SECONDS ? left : null)
    }, 1000)
    return () => clearInterval(t)
  }, [store.user?.id, store.sessionLastActive]) // eslint-disable-line react-hooks/exhaustive-deps
  return remaining
}

export default function Root() {
  const store = useStore()
  const { user } = store
  const navigate = useNavigate()
  const location = useLocation()
  const [auth, setAuth] = useState<'login' | 'register' | null>(null)
  const [applyJob, setApplyJob] = useState<Job | null>(null)
  const pending = useRef<Job | null>(null)
  const [toasts, setToasts] = useState<Toast[]>([])
  const [menu, setMenu] = useState(false)
  const role = user?.role ?? 'guest'
  const nav = NAV.filter((n) => n.roles.includes(role))

  const toast = useCallback<UI['toast']>((text, tone = 'ok') => {
    const id = Date.now() + Math.random()
    setToasts((t) => [...t, { id, text, tone }])
    setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), 4500)
  }, [])
  const ui: UI = {
    openAuth: (tab = 'login', then) => { pending.current = then ?? null; setAuth(tab) },
    openApply: (job) => { if (!store.user) { pending.current = job; setAuth('login') } else setApplyJob(job) },
    toast,
  }

  const prevUser = useRef(user?.id)
  useEffect(() => {
    if (user && prevUser.current !== user.id) {
      if (pending.current && user.role === 'seeker') { setApplyJob(pending.current); pending.current = null }
      else if (location.pathname === '/' || location.pathname === '/404') navigate(HOME[user.role])
      toast(`Signed in as ${ROLE_LABEL[user.role]}`, 'info')
    }
    prevUser.current = user?.id
  }, [user?.id]) // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { window.scrollTo(0, 0); setMenu(false) }, [location.pathname])

  const remaining = useIdleTimeout(() => { store.logout('timeout'); navigate('/'); toast('You were signed out after 30 minutes of inactivity.', 'info') })
  const signOut = () => { store.logout(); navigate('/'); toast('Signed out', 'info') }

  return (
    <UICtx.Provider value={ui}>
      <div className="flex min-h-screen flex-col">
        <a href="#main" className="sr-only focus:not-sr-only focus:absolute focus:left-4 focus:top-4 focus:z-50 focus:bg-foreground focus:px-4 focus:py-2 focus:text-white">Skip to content</a>
        <header className="sticky top-0 z-40 border-b border-foreground bg-background/90 backdrop-blur">
          <nav className="mx-auto flex max-w-7xl items-center gap-4 px-5 py-3 sm:gap-8 sm:px-8" aria-label="Primary">
            <Link to={user ? HOME[user.role] : '/'} className="flex items-center gap-2 text-lg font-bold tracking-tight">
              <span className="grid size-7 place-items-center bg-primary text-sm text-white">R</span>RwandaHire
            </Link>
            <ul className="hidden flex-1 items-center gap-1 lg:flex">
              {nav.map((n) => (
                <li key={n.to}>
                  <NavLink to={n.to} end={n.to === '/'} className={({ isActive }) => `px-3 py-2 text-sm font-medium transition ${isActive ? 'text-foreground underline decoration-primary decoration-2 underline-offset-[10px]' : 'text-muted hover:text-foreground'}`}>{n.label}</NavLink>
                </li>
              ))}
            </ul>
            <div className="ml-auto flex items-center gap-3">
              {user ? (
                <>
                  <Notifications />
                  <div className="relative">
                    <button onClick={() => setMenu(!menu)} aria-expanded={menu} className="flex items-center gap-2.5 border border-border bg-white py-1 pl-1 pr-3 hover:border-foreground">
                      <span className="grid size-8 place-items-center bg-foreground text-xs font-semibold text-white">{user.name.split(' ').map((w) => w[0]).slice(0, 2).join('')}</span>
                      <span className="hidden text-left leading-tight sm:block"><span className="block text-sm font-semibold">{user.name}</span><span className="block font-mono text-[10px] uppercase tracking-wider text-muted">{ROLE_LABEL[user.role]}</span></span>
                    </button>
                    {menu && (
                      <div className="absolute right-0 top-12 z-50 w-56 border border-foreground bg-background py-1 shadow-xl">
                        <Link to="/account" className="block px-4 py-2.5 text-sm hover:bg-white">Account & security</Link>
                        {user.role === 'seeker' && <Link to="/cv" className="block px-4 py-2.5 text-sm hover:bg-white">My CV profile</Link>}
                        <button onClick={signOut} className="block w-full border-t border-border px-4 py-2.5 text-left text-sm hover:bg-white hover:text-primary">Sign out</button>
                      </div>
                    )}
                  </div>
                </>
              ) : (
                <>
                  <button onClick={() => ui.openAuth('register')} className="hidden text-sm font-medium text-muted hover:text-foreground sm:block">Register</button>
                  <button onClick={() => ui.openAuth('login')} className="bg-foreground px-5 py-2.5 text-sm font-semibold text-white hover:bg-black">Sign in</button>
                </>
              )}
            </div>
          </nav>
          {nav.length > 1 && (
            <div className="flex gap-1 overflow-x-auto border-t border-border px-5 lg:hidden">
              {nav.map((n) => <NavLink key={n.to} to={n.to} end={n.to === '/'} className={({ isActive }) => `whitespace-nowrap px-3 py-2.5 text-sm ${isActive ? 'font-semibold text-primary' : 'text-muted'}`}>{n.label}</NavLink>)}
            </div>
          )}
        </header>

        <main id="main" className="mx-auto w-full max-w-7xl flex-1 px-5 pb-24 sm:px-8">
          <Outlet />
        </main>

        <footer className="border-t border-foreground">
          <div className="mx-auto grid max-w-7xl gap-6 px-5 py-10 text-sm sm:px-8 md:grid-cols-[1.5fr_1fr_1fr]">
            <div>
              <p className="flex items-center gap-2 font-bold"><span className="grid size-6 place-items-center bg-primary text-xs text-white">R</span>RwandaHire</p>
              <p className="mt-2 max-w-sm text-muted">One platform for vacancies, applications, CVs and the recruitment workflow that connects them.</p>
            </div>
            <div className="space-y-1.5 text-muted">
              <p className="font-mono text-[11px] uppercase tracking-wider text-foreground">Data protection</p>
              <p>CVs are visible only to the employer you apply to and recruitment staff. Every access is logged.</p>
            </div>
            <div className="space-y-1.5 text-muted">
              <p className="font-mono text-[11px] uppercase tracking-wider text-foreground">Prototype</p>
              <p>Recruitment screens use local demo data until Oracle integration is complete. AI answers use read-only Oracle analytics.</p>
              <button onClick={() => { if (confirm('Reset all demo data? This signs you out.')) { store.resetDemo(); navigate('/') } }} className="underline underline-offset-2 hover:text-foreground">Reset demo data</button>
            </div>
          </div>
        </footer>

        <AiChat />
        {auth && <AuthModal initialTab={auth} onClose={() => setAuth(null)} />}
        {applyJob && user?.role === 'seeker' && <ApplyModal job={applyJob} onClose={() => setApplyJob(null)} onGoToCv={() => { setApplyJob(null); navigate('/cv') }} />}
        {remaining !== null && (
          <Modal title="Still there?" eyebrow="Session timeout" onClose={() => store.touch()}>
            <p className="text-[15px]">For your security you’ll be signed out in <strong className="font-mono text-primary">{Math.floor(remaining / 60)}:{String(remaining % 60).padStart(2, '0')}</strong>.</p>
            <div className="mt-6 flex gap-3"><Button onClick={() => store.touch()} className="flex-1">Stay signed in</Button><Button variant="ghost" onClick={signOut}>Sign out</Button></div>
          </Modal>
        )}
        <div aria-live="polite" className="pointer-events-none fixed bottom-5 left-1/2 z-[60] flex w-[min(420px,92vw)] -translate-x-1/2 flex-col gap-2">
          {toasts.map((t) => (
            <div key={t.id} className={`pointer-events-auto border-l-4 bg-foreground px-4 py-3 text-sm text-white shadow-xl ${t.tone === 'error' ? 'border-primary' : t.tone === 'ok' ? 'border-ok' : 'border-white/40'}`}>{t.text}</div>
          ))}
        </div>
      </div>
    </UICtx.Provider>
  )
}
