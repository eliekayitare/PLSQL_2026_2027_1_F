import { createContext, useContext, useEffect, useRef, useState, type ReactNode } from 'react'
import { hashPassword, safeEqual } from './crypto'

export type Role = 'seeker' | 'employer' | 'officer' | 'manager' | 'admin'
export type Stage = 'Submitted' | 'Shortlisted' | 'Interview' | 'Decision'
export type EmploymentType = 'Full-time' | 'Part-time' | 'Contract' | 'Internship'

export type User = {
  id: string; name: string; email: string; passwordHash: string; role: Role; active: boolean; company?: string
  createdAt: string; lastLogin?: string; failedAttempts: number; lockedUntil?: string
}
export type CV = { userId: string; headline: string; phone: string; location: string; linkedin: string; summary: string; experience: string; education: string; skills: string; updatedAt: string; sourceFile?: string }
export type Job = {
  id: string; employerId: string; company: string; title: string; description: string; qualifications: string
  location: string; type: EmploymentType; salary: string; publishDate: string; closingDate: string; closed: boolean; closedAt?: string
}
export type HistoryEntry = { label: string; at: string; by: string }
export type Application = {
  id: string; jobId: string; seekerId: string; date: string; stage: Stage
  status: 'Active' | 'Withdrawn' | 'Not progressed'
  shared: OptionalCvField[]; cover: string
  interview?: { date: string; time: string; mode: string }
  decision?: 'Hired' | 'Not hired'; decidedAt?: string
  history: HistoryEntry[]
}
export type Notice = { id: string; userId: string; text: string; date: string; read: boolean; link?: string }
export type Audit = { id: string; date: string; actorId: string; action: string; detail: string }
export type Backup = { id: string; at: string; kind: 'auto' | 'manual'; size: number; data: string }

export const STAGES: Stage[] = ['Submitted', 'Shortlisted', 'Interview', 'Decision']
export const OPTIONAL_FIELDS = ['phone', 'location', 'linkedin', 'experience', 'education'] as const
export type OptionalCvField = (typeof OPTIONAL_FIELDS)[number]
export const ROLE_LABEL: Record<Role, string> = { seeker: 'Job seeker', employer: 'Employer', officer: 'Recruitment officer', manager: 'Hiring manager', admin: 'System administrator' }
export const EMPLOYMENT_TYPES: EmploymentType[] = ['Full-time', 'Part-time', 'Contract', 'Internship']

export const todayISO = () => new Date().toISOString().slice(0, 10)
const addDays = (n: number) => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10)
const at = (n: number, h = 10) => { const d = new Date(Date.now() + n * 864e5); d.setHours(h, 0, 0, 0); return d.toISOString() }
const now = () => new Date().toISOString()
export const uid = (p: string) => `${p}-${[...crypto.getRandomValues(new Uint8Array(4))].map((b) => b.toString(36).padStart(2, '0')).join('').slice(0, 6).toUpperCase()}`
export const fmtDate = (iso: string) => new Date(iso).toLocaleDateString('en-GB', { day: '2-digit', month: 'short', year: 'numeric' })
export const fmtTime = (iso: string) => new Date(iso).toLocaleString('en-GB', { day: '2-digit', month: 'short', hour: '2-digit', minute: '2-digit' })
export const daysBetween = (a: string, b: string) => Math.max(0, Math.round((new Date(b).getTime() - new Date(a).getTime()) / 864e5))

/** BR-JP-02 + FR-JP-03: open only if not closed and on/before closing date (auto-close). */
export const isOpen = (j: Job) => !j.closed && todayISO() <= j.closingDate

export const DEMO_PASSWORD = 'Demo#2026'
export const MAX_ATTEMPTS = 5
export const LOCK_MINUTES = 15
export const SESSION_MINUTES = 30

type State = { version: 3; users: User[]; cvs: CV[]; jobs: Job[]; apps: Application[]; notices: Notice[]; audit: Audit[] }

// PBKDF2(Demo#2026, userId) — precomputed so demo accounts never store plaintext.
const H: Record<string, string> = {
  'U-SEEK1': '76adf5781846ddcb5a2a441a98c96028e46acacf142c79e9532a773f5c5b6a73',
  'U-SEEK2': '233da87cd6e76210ade9470ed7b3185e178c6435c4c6e4d1ef95827b6b2af804',
  'U-SEEK3': 'ecfc2d5c89210f93e6c300b918a155384c69a5555d556e3b439e3b60506d9534',
  'U-EMP1': '66ecdd4b35dc96e6aae099df26782a1404f8928df0c46b4121ce345d9a9829cb',
  'U-EMP2': '69022f4518e967c0d6cfef571b13e839061ab1db57b31df96541f0c76d9f4908',
  'U-OFF1': 'a36573d2247437b0bbd4587a935a6041d5b2f02113669509b6c8b67278aced09',
  'U-MGR1': '3a48c66893df951d2162d8dc2606df68ac85983f4be455bd8dc1374b1d28f620',
  'U-ADM1': '58017e3470a8b3b9889a51d7204f3c54f8aab67f1ccd357d14f53c30aa4f5839',
}

const seed = (): State => {
  const c = at(-60)
  const mk = (id: string, name: string, email: string, role: Role, company?: string): User =>
    ({ id, name, email, role, company, passwordHash: H[id] ?? '!', active: true, createdAt: c, failedAttempts: 0 })
  const users: User[] = [
    mk('U-SEEK1', 'Amara Osei', 'seeker@demo.io', 'seeker'),
    mk('U-SEEK2', 'Jonas Lindqvist', 'jonas@demo.io', 'seeker'),
    mk('U-SEEK3', 'Priya Raman', 'priya@demo.io', 'seeker'),
    mk('U-SEEK4', 'Mateo Rossi', 'mateo.rossi@mail.com', 'seeker'),
    mk('U-SEEK5', 'Hana Kobayashi', 'hana.k@mail.com', 'seeker'),
    mk('U-SEEK6', 'Lukas Weber', 'l.weber@mail.com', 'seeker'),
    mk('U-SEEK7', 'Fatima Zahra', 'fzahra@mail.com', 'seeker'),
    mk('U-SEEK8', 'Oliver Byrne', 'obyrne@mail.com', 'seeker'),
    mk('U-EMP1', 'Northwind HR', 'employer@demo.io', 'employer', 'Northwind Labs'),
    mk('U-EMP2', 'Ledgerly Talent', 'ledgerly@demo.io', 'employer', 'Ledgerly'),
    mk('U-OFF1', 'Sofia Brandt', 'officer@demo.io', 'officer'),
    mk('U-MGR1', 'Daniel Achebe', 'manager@demo.io', 'manager'),
    mk('U-ADM1', 'Root Admin', 'admin@demo.io', 'admin'),
  ]
  const profiles: [string, string, string, string][] = [
    ['U-SEEK1', 'Backend engineer · 6 yrs', 'Go, Postgres, Kafka, AWS', 'Berlin, DE'],
    ['U-SEEK2', 'Product designer · 8 yrs', 'Figma, Design systems, Research', 'Stockholm, SE'],
    ['U-SEEK3', 'Interaction designer · 4 yrs', 'Prototyping, Accessibility, UX writing', 'London, UK'],
    ['U-SEEK4', 'Data analyst · 3 yrs', 'SQL, Python, dbt, Looker', 'Milan, IT'],
    ['U-SEEK5', 'Frontend engineer · 5 yrs', 'React, TypeScript, Testing Library', 'Remote'],
    ['U-SEEK6', 'Compliance specialist · 7 yrs', 'AML, KYC, Reporting', 'Dublin, IE'],
    ['U-SEEK7', 'Operations coordinator · 2 yrs', 'Process mapping, Excel, SAP', 'Copenhagen, DK'],
    ['U-SEEK8', 'Platform engineer · 9 yrs', 'Kubernetes, Terraform, Go', 'Amsterdam, NL'],
  ]
  const cvs: CV[] = profiles.map(([userId, headline, skills, location]) => ({
    userId, headline, skills, location, phone: '+49 151 2345678', linkedin: `https://linkedin.com/in/${userId.toLowerCase()}`, updatedAt: c,
    summary: 'Pragmatic professional with a track record of shipping reliable, well-documented work in cross-functional teams.',
    experience: '2021–now · Senior role at a European scale-up\n2017–2021 · Mid-level role at an agency', education: 'BSc, Technical University',
  }))
  const job = (id: string, emp: 1 | 2, title: string, location: string, type: EmploymentType, salary: string, pub: number, close: number, description: string, qualifications: string): Job =>
    ({ id, employerId: `U-EMP${emp}`, company: emp === 1 ? 'Northwind Labs' : 'Ledgerly', title, location, type, salary, publishDate: addDays(pub), closingDate: addDays(close), closed: false, description, qualifications })
  const jobs: Job[] = [
    job('J-1042', 1, 'Senior Product Designer', 'Berlin · Hybrid', 'Full-time', '€78–92k', -6, 24, 'Lead end-to-end design for our logistics platform used by 1,200 warehouses. You will own discovery, prototyping and design QA across two squads.', '5+ years product design\nDesign-systems experience\nPortfolio required'),
    job('J-1038', 2, 'Backend Engineer, Payments', 'Remote · EU', 'Full-time', '€70–85k', -20, 12, 'Build reliable settlement services handling 3M transactions per day, with a strong focus on correctness and observability.', 'Go or Java\nDistributed systems\nPCI-DSS awareness a plus'),
    job('J-1031', 2, 'Data Analyst', 'Amsterdam · On-site', 'Full-time', '€55–64k', -18, 14, 'Turn transaction data into weekly insights for finance and risk teams, and maintain our core dbt models.', 'SQL, Python\nStakeholder communication'),
    job('J-1027', 1, 'Frontend Engineer', 'Remote', 'Part-time', '€40–48k (0.6 FTE)', -12, 10, 'Ship accessible React interfaces for our carrier dashboard alongside a senior engineer.', 'React, TypeScript\nWCAG 2.2 knowledge'),
    job('J-1020', 1, 'Operations Intern', 'Copenhagen', 'Internship', 'DKK 14k / month', -9, 30, 'Support warehouse onboarding and document operational processes for new sites.', 'Enrolled in a relevant degree\nEnglish C1'),
    job('J-1017', 1, 'Platform Engineer', 'Berlin · Hybrid', 'Full-time', '€80–95k', -50, -8, 'Own our Kubernetes platform and developer tooling.', 'Kubernetes, Terraform\n5+ years infrastructure'),
    job('J-1011', 2, 'Compliance Associate', 'Dublin', 'Contract', '€420 / day', -45, -3, 'Maintain KYC procedures and prepare regulator reports.', 'AML/KYC background\n3+ years in financial services'),
    job('J-1050', 2, 'Customer Success Manager', 'Lisbon · Hybrid', 'Full-time', '€42–50k', -1, 35, 'Onboard new merchant accounts and drive adoption of Ledgerly Payouts.', 'B2B SaaS account management\nPortuguese and English'),
  ]
  // Deterministic sample applications with realistic stage histories.
  const plan: [string, string, number, Stage, Application['status'], Application['decision']?][] = [
    ['J-1017', 'U-SEEK8', -46, 'Decision', 'Active', 'Hired'],
    ['J-1017', 'U-SEEK1', -44, 'Decision', 'Active', 'Not hired'],
    ['J-1017', 'U-SEEK5', -43, 'Submitted', 'Not progressed'],
    ['J-1011', 'U-SEEK6', -40, 'Decision', 'Active', 'Hired'],
    ['J-1011', 'U-SEEK4', -38, 'Shortlisted', 'Withdrawn'],
    ['J-1038', 'U-SEEK1', -17, 'Interview', 'Active'],
    ['J-1038', 'U-SEEK8', -15, 'Interview', 'Active'],
    ['J-1038', 'U-SEEK5', -14, 'Shortlisted', 'Active'],
    ['J-1031', 'U-SEEK4', -16, 'Decision', 'Active', 'Hired'],
    ['J-1031', 'U-SEEK6', -13, 'Submitted', 'Not progressed'],
    ['J-1027', 'U-SEEK5', -10, 'Shortlisted', 'Active'],
    ['J-1027', 'U-SEEK3', -8, 'Submitted', 'Active'],
    ['J-1042', 'U-SEEK2', -5, 'Shortlisted', 'Active'],
    ['J-1042', 'U-SEEK3', -3, 'Submitted', 'Active'],
    ['J-1042', 'U-SEEK5', -2, 'Submitted', 'Active'],
    ['J-1020', 'U-SEEK7', -6, 'Interview', 'Active'],
    ['J-1050', 'U-SEEK7', 0, 'Submitted', 'Active'],
  ]
  let n = 0
  const apps: Application[] = plan.map(([jobId, seekerId, d, stage, status, decision]) => {
    const si = STAGES.indexOf(stage)
    const history: HistoryEntry[] = [{ label: 'Submitted', at: at(d, 9), by: 'Applicant' }]
    if (si >= 1) history.push({ label: 'Shortlisted', at: at(d + 2), by: 'Sofia Brandt' })
    if (si >= 2) history.push({ label: 'Interview scheduled', at: at(d + 4), by: 'Sofia Brandt' })
    if (si >= 3) history.push({ label: `Decision: ${decision}`, at: at(d + 9, 15), by: 'Daniel Achebe' })
    if (status === 'Not progressed') history.push({ label: 'Screened out', at: at(d + 2), by: 'Sofia Brandt' })
    if (status === 'Withdrawn') history.push({ label: 'Withdrawn', at: at(d + 3), by: 'Applicant' })
    return {
      id: `APP-${(4096 + n++ * 7919).toString(36).toUpperCase().padStart(5, '0')}`, jobId, seekerId, date: addDays(d), stage, status, decision,
      decidedAt: si >= 3 ? at(d + 9, 15) : undefined, shared: ['phone', 'location', 'linkedin', 'experience', 'education'],
      cover: 'I have followed your work for a while and believe my experience maps closely to the responsibilities in this role.',
      interview: si >= 2 ? { date: addDays(stage === 'Interview' ? 3 + n % 4 : d + 6), time: '10:30', mode: 'Video call' } : undefined, history,
    }
  })
  jobs.find((j) => j.id === 'J-1017')!.closed = true
  return { version: 3, users, cvs, jobs, apps, notices: [], audit: [{ id: uid('LOG'), date: now(), actorId: 'system', action: 'System initialised', detail: 'Seed dataset loaded' }] }
}

const KEY = 'hireline-state-v3'
const BACKUP_KEY = 'hireline-backups'
const SESSION_KEY = 'hireline-session'

function isState(x: unknown): x is State {
  const s = x as State
  return !!s && s.version === 3 && ['users', 'cvs', 'jobs', 'apps', 'notices', 'audit'].every((k) => Array.isArray((s as Record<string, unknown>)[k]))
}
const load = (): State => {
  try { const s = JSON.parse(localStorage.getItem(KEY) ?? 'null'); if (isState(s)) return s } catch { /* corrupted: fall back */ }
  return seed()
}
const loadBackups = (): Backup[] => { try { return JSON.parse(localStorage.getItem(BACKUP_KEY) ?? '[]') } catch { return [] } }

type Fail = { ok: false; error: string }
type Result = { ok: true } | Fail
const ok: Result = { ok: true }
const fail = (error: string): Fail => ({ ok: false, error })

function useStoreImpl() {
  const [s, setS] = useState<State>(load)
  const [backups, setBackups] = useState<Backup[]>(loadBackups)
  const [session, setSession] = useState<{ id: string; lastActive: number } | null>(() => {
    try { const v = JSON.parse(sessionStorage.getItem(SESSION_KEY) ?? 'null'); return v && Date.now() - v.lastActive < SESSION_MINUTES * 6e4 ? v : null } catch { return null }
  })
  const saveError = useRef(false)

  useEffect(() => { // NFR-REL-01: persist every change; surface quota failures instead of silently losing data
    try { localStorage.setItem(KEY, JSON.stringify(s)); saveError.current = false } catch { saveError.current = true }
  }, [s])
  useEffect(() => { session ? sessionStorage.setItem(SESSION_KEY, JSON.stringify(session)) : sessionStorage.removeItem(SESSION_KEY) }, [session])
  useEffect(() => { try { localStorage.setItem(BACKUP_KEY, JSON.stringify(backups)) } catch { /* ignore */ } }, [backups])
  // NFR-REL-02: automatic daily backup, keeping the latest 7.
  useEffect(() => {
    const last = backups.find((b) => b.kind === 'auto')
    if (!last || Date.now() - new Date(last.at).getTime() > 864e5) snapshot('auto')
  }, []) // eslint-disable-line react-hooks/exhaustive-deps
  // Cross-tab sync: another tab's changes become visible here (NFR-PER-02 in spirit).
  useEffect(() => {
    const h = (e: StorageEvent) => { if (e.key === KEY && e.newValue) { try { const v = JSON.parse(e.newValue); if (isState(v)) setS(v) } catch { /* ignore */ } } }
    window.addEventListener('storage', h)
    return () => window.removeEventListener('storage', h)
  }, [])

  const user = s.users.find((u) => u.id === session?.id && u.active) ?? null
  const userById = (id: string) => s.users.find((u) => u.id === id)
  const jobById = (id: string) => s.jobs.find((j) => j.id === id)
  const cvOf = (userId: string) => s.cvs.find((c) => c.userId === userId)
  const appById = (id: string) => s.apps.find((a) => a.id === id)

  const log = (st: State, action: string, detail: string, actorId = user?.id ?? 'system'): State =>
    ({ ...st, audit: [{ id: uid('LOG'), date: now(), actorId, action, detail }, ...st.audit].slice(0, 2000) })
  const notify = (st: State, userIds: string[], text: string, link?: string): State =>
    ({ ...st, notices: [...userIds.map((userId) => ({ id: uid('N'), userId, text, link, date: now(), read: false })), ...st.notices] })
  const need = (...roles: Role[]): Fail | null => (user && roles.includes(user.role) ? null : fail('You are not authorised to perform this action')) // BR-UA-03
  const patchApp = (st: State, id: string, patch: Partial<Application>, label: string): State =>
    ({ ...st, apps: st.apps.map((x) => (x.id === id ? { ...x, ...patch, history: [...x.history, { label, at: now(), by: user?.name ?? 'System' }] } : x)) })

  function snapshot(kind: Backup['kind']) {
    const data = JSON.stringify(s)
    const b: Backup = { id: uid('BK'), at: now(), kind, size: data.length, data }
    setBackups((prev) => {
      const all = [b, ...prev]
      return [...all.filter((x) => x.kind === 'auto').slice(0, 7), ...all.filter((x) => x.kind === 'manual').slice(0, 5)].sort((x, y) => y.at.localeCompare(x.at))
    })
    return b
  }

  /** FR-CV-04 / BR-CV-02 / NFR-SEC-05 */
  const canViewCv = (app: Application) => {
    if (!user) return false
    if (user.id === app.seekerId) return true
    if (user.role === 'employer') return jobById(app.jobId)?.employerId === user.id
    return user.role === 'officer' || user.role === 'manager'
  }

  return {
    state: s, backups, user, userById, jobById, cvOf, appById, canViewCv, sessionLastActive: session?.lastActive ?? 0,
    saveFailed: () => saveError.current,

    // ---------- Authentication (FR-UA-01/02, NFR-SEC-01)
    async verifyCredentials(email: string, password: string): Promise<{ ok: true; user: User } | Fail> {
      const u = s.users.find((x) => x.email.toLowerCase() === email.trim().toLowerCase())
      const generic = 'Email or password is incorrect'
      if (!u) { await hashPassword(password, 'timing-pad'); return fail(generic) } // equalise timing for unknown emails
      if (u.lockedUntil && new Date(u.lockedUntil) > new Date()) return fail(`Account temporarily locked after ${MAX_ATTEMPTS} failed attempts. Try again after ${fmtTime(u.lockedUntil)}.`)
      const good = safeEqual(await hashPassword(password, u.id), u.passwordHash)
      if (!good) {
        const attempts = u.failedAttempts + 1
        const lock = attempts >= MAX_ATTEMPTS ? new Date(Date.now() + LOCK_MINUTES * 6e4).toISOString() : undefined
        setS((st) => log({ ...st, users: st.users.map((x) => (x.id === u.id ? { ...x, failedAttempts: lock ? 0 : attempts, lockedUntil: lock } : x)) }, lock ? 'Account locked' : 'Failed login', u.email, u.id))
        return fail(lock ? `Too many failed attempts. Account locked for ${LOCK_MINUTES} minutes.` : `${generic}. ${MAX_ATTEMPTS - attempts} attempt${MAX_ATTEMPTS - attempts === 1 ? '' : 's'} left.`)
      }
      if (!u.active) return fail('This account has been deactivated. Contact your administrator.')
      return { ok: true, user: u }
    },
    startSession(u: User) {
      setSession({ id: u.id, lastActive: Date.now() })
      setS((st) => log({ ...st, users: st.users.map((x) => (x.id === u.id ? { ...x, failedAttempts: 0, lockedUntil: undefined, lastLogin: now() } : x)) }, 'Login', `${u.email} signed in (2FA verified)`, u.id))
    },
    touch() { setSession((v) => (v ? { ...v, lastActive: Date.now() } : v)) },
    logout(reason?: 'timeout') {
      if (user) setS((st) => log(st, reason === 'timeout' ? 'Session expired' : 'Logout', user.email))
      setSession(null)
    },
    emailExists: (email: string) => s.users.some((u) => u.email.toLowerCase() === email.trim().toLowerCase()),

    async register(d: { name: string; email: string; password: string; role: 'seeker' | 'employer'; company?: string }): Promise<Result> {
      if (s.users.some((u) => u.email.toLowerCase() === d.email.toLowerCase())) return fail('An account with this email already exists (one role per account)') // BR-UA-01
      const id = uid('U')
      const u: User = { id, name: d.name, email: d.email, role: d.role, company: d.company, passwordHash: await hashPassword(d.password, id), active: true, createdAt: now(), failedAttempts: 0, lastLogin: now() }
      setS((st) => log({ ...st, users: [...st.users, u] }, 'Account created', `${u.email} registered as ${ROLE_LABEL[u.role]}`, u.id))
      setSession({ id, lastActive: Date.now() })
      return ok
    },
    async resetPassword(email: string, password: string): Promise<Result> {
      const u = s.users.find((x) => x.email.toLowerCase() === email.trim().toLowerCase())
      if (!u) return fail('No account found')
      const hash = await hashPassword(password, u.id)
      setS((st) => log({ ...st, users: st.users.map((x) => (x.id === u.id ? { ...x, passwordHash: hash, failedAttempts: 0, lockedUntil: undefined } : x)) }, 'Password reset', u.email, u.id))
      return ok
    },
    async changePassword(current: string, next: string): Promise<Result> {
      if (!user) return fail('Not signed in')
      if (!safeEqual(await hashPassword(current, user.id), user.passwordHash)) return fail('Current password is incorrect')
      const hash = await hashPassword(next, user.id)
      setS((st) => log({ ...st, users: st.users.map((x) => (x.id === user.id ? { ...x, passwordHash: hash } : x)) }, 'Password changed', user.email))
      return ok
    },
    updateProfile(name: string): Result {
      if (!user) return fail('Not signed in')
      setS((st) => log({ ...st, users: st.users.map((x) => (x.id === user.id ? { ...x, name } : x)) }, 'Profile updated', user.email))
      return ok
    },

    // ---------- Admin (FR-UA-03, BR-UA-02)
    async adminCreateUser(d: { name: string; email: string; role: 'officer' | 'manager'; password: string }): Promise<Result> {
      const g = need('admin'); if (g) return g
      if (s.users.some((u) => u.email.toLowerCase() === d.email.toLowerCase())) return fail('Email already in use')
      const id = uid('U')
      const u: User = { id, name: d.name, email: d.email, role: d.role, passwordHash: await hashPassword(d.password, id), active: true, createdAt: now(), failedAttempts: 0 }
      setS((st) => log({ ...st, users: [...st.users, u] }, 'Account created', `${u.email} created as ${ROLE_LABEL[u.role]}`))
      return ok
    },
    adminUpdateUser(id: string, patch: Partial<Pick<User, 'name' | 'email' | 'active'>> & { unlock?: boolean }): Result {
      const g = need('admin'); if (g) return g
      if (id === user!.id && patch.active === false) return fail('You cannot deactivate your own account')
      if (patch.email && s.users.some((u) => u.id !== id && u.email.toLowerCase() === patch.email!.toLowerCase())) return fail('Email already in use')
      const target = userById(id)!
      const { unlock, ...rest } = patch
      const action = unlock ? 'Account unlocked' : patch.active === undefined ? 'Account modified' : patch.active ? 'Account reactivated' : 'Account deactivated'
      setS((st) => log({ ...st, users: st.users.map((u) => (u.id === id ? { ...u, ...rest, ...(unlock ? { lockedUntil: undefined, failedAttempts: 0 } : {}) } : u)) }, action, target.email))
      return ok
    },

    // ---------- Vacancies (FR-JP-01..03, BR-JP-01, BR-JP-03)
    saveJob(d: Omit<Job, 'id' | 'employerId' | 'company' | 'publishDate' | 'closed' | 'closedAt'>, id?: string): { ok: true; id: string } | Fail {
      const g = need('employer'); if (g) return g
      const existing = id ? jobById(id) : undefined
      const publishDate = existing?.publishDate ?? todayISO()
      if (d.closingDate <= publishDate) return fail('Closing date must be later than the publish date') // BR-JP-01
      if (existing) {
        if (existing.employerId !== user!.id) return fail('Only the employer who created this vacancy can edit it')
        if (!isOpen(existing)) return fail('Closed vacancies cannot be edited')
        setS((st) => log({ ...st, jobs: st.jobs.map((x) => (x.id === id ? { ...x, ...d } : x)) }, 'Vacancy edited', `${id} · ${d.title}`))
        return { ok: true, id: id! }
      }
      const j: Job = { ...d, id: uid('J'), employerId: user!.id, company: user!.company ?? user!.name, publishDate, closed: false }
      setS((st) => log({ ...st, jobs: [j, ...st.jobs] }, 'Vacancy published', `${j.id} · ${j.title}`))
      return { ok: true, id: j.id }
    },
    closeJob(id: string): Result {
      const g = need('employer'); if (g) return g
      if (jobById(id)?.employerId !== user!.id) return fail('Only the owning employer can close this vacancy')
      setS((st) => log({ ...st, jobs: st.jobs.map((x) => (x.id === id ? { ...x, closed: true, closedAt: now() } : x)) }, 'Vacancy closed', id))
      return ok
    },

    // ---------- CV (FR-CV-01/02, BR-CV-01)
    saveCv(d: Omit<CV, 'userId' | 'updatedAt'>): Result {
      const g = need('seeker'); if (g) return g
      const next: CV = { ...d, userId: user!.id, updatedAt: now() }
      setS((st) => log({ ...st, cvs: [...st.cvs.filter((c) => c.userId !== user!.id), next] }, 'CV profile saved', user!.email))
      return ok
    },
    logCvAccess(app: Application) { setS((st) => log(st, 'CV accessed', `${userById(app.seekerId)?.name}'s CV via ${app.id}`)) }, // NFR-SEC-04

    // ---------- Applications (FR-JA-01..05)
    apply(jobId: string, shared: OptionalCvField[], cover: string): { ok: true; app: Application } | Fail {
      const g = need('seeker'); if (g) return g
      const job = jobById(jobId)
      if (!job || !isOpen(job)) return fail('This vacancy is no longer accepting applications') // BR-JP-02
      if (!cvOf(user!.id)) return fail('Create your CV profile before applying')
      if (s.apps.some((a) => a.jobId === jobId && a.seekerId === user!.id && a.status === 'Active')) return fail('You already hold an active application for this vacancy') // BR-JA-01
      const app: Application = { id: uid('APP'), jobId, seekerId: user!.id, date: todayISO(), stage: 'Submitted', status: 'Active', shared, cover, history: [{ label: 'Submitted', at: now(), by: 'Applicant' }] }
      setS((st) => notify(log({ ...st, apps: [app, ...st.apps] }, 'Application submitted', `${app.id} → ${job.title}`), [user!.id],
        `Acknowledgement: application ${app.id} for “${job.title}” at ${job.company} was received.`, `/applications/${app.id}`)) // FR-JA-02
      return { ok: true, app }
    },
    withdraw(appId: string): Result {
      const a = appById(appId)
      if (!a || a.seekerId !== user?.id) return fail('Not your application')
      if (a.stage === 'Decision') return fail('Applications cannot be withdrawn after a decision') // BR-JA-02
      if (a.status !== 'Active') return fail('This application is no longer active')
      setS((st) => log(patchApp(st, appId, { status: 'Withdrawn' }, 'Withdrawn'), 'Application withdrawn', appId))
      return ok
    },

    // ---------- Workflow (FR-RW-01..05, BR-JA-03, BR-RW-01..03)
    shortlist(appId: string): Result {
      const g = need('officer'); if (g) return g
      const a = appById(appId)!
      if (a.stage !== 'Submitted' || a.status !== 'Active') return fail('Only submitted applications can be shortlisted')
      setS((st) => notify(log(patchApp(st, appId, { stage: 'Shortlisted' }, 'Shortlisted'), 'Application shortlisted', appId), [a.seekerId],
        `Your application ${appId} for “${jobById(a.jobId)!.title}” has been shortlisted.`, `/applications/${appId}`))
      return ok
    },
    screenOut(appId: string, reason: string): Result {
      const g = need('officer'); if (g) return g
      const a = appById(appId)!
      if (a.status !== 'Active' || a.stage === 'Decision') return fail('This application cannot be screened out')
      setS((st) => notify(log(patchApp(st, appId, { status: 'Not progressed' }, `Screened out · ${reason}`), 'Application screened out', `${appId} (${reason})`), [a.seekerId],
        `Your application ${appId} for “${jobById(a.jobId)!.title}” will not progress further. Thank you for applying.`, `/applications/${appId}`))
      return ok
    },
    scheduleInterview(appId: string, iv: { date: string; time: string; mode: string }): Result {
      const g = need('officer'); if (g) return g
      const a = appById(appId)!
      if (a.stage !== 'Shortlisted' || a.status !== 'Active') return fail('An application must be shortlisted before an interview is scheduled') // BR-RW-01
      if (iv.date < todayISO()) return fail('Interview date cannot be in the past')
      const clash = s.apps.find((x) => x.id !== appId && x.stage === 'Interview' && x.interview?.date === iv.date && x.interview.time === iv.time)
      if (clash) return fail(`That slot is already booked for ${userById(clash.seekerId)?.name}. Choose another time.`)
      const managers = s.users.filter((u) => u.role === 'manager' && u.active).map((u) => u.id)
      const job = jobById(a.jobId)!
      setS((st) => {
        let n = log(patchApp(st, appId, { stage: 'Interview', interview: iv }, `Interview scheduled · ${fmtDate(iv.date)} ${iv.time}`), 'Interview scheduled', `${appId} on ${iv.date} ${iv.time}`)
        n = notify(n, [a.seekerId], `Interview for “${job.title}”: ${fmtDate(iv.date)} at ${iv.time} (${iv.mode}).`, `/applications/${appId}`)
        return notify(n, managers, `Interview with ${userById(a.seekerId)?.name} for “${job.title}”: ${fmtDate(iv.date)} at ${iv.time}.`, '/decisions')
      })
      return ok
    },
    recordDecision(appId: string, decision: 'Hired' | 'Not hired', note: string): Result {
      const g = need('manager'); if (g) return g // BR-RW-02
      const a = appById(appId)!
      if (a.stage !== 'Interview' || a.status !== 'Active') return fail('A decision can only be recorded after the interview stage') // BR-JA-03
      if (decision === 'Hired' && s.apps.some((x) => x.jobId === a.jobId && x.decision === 'Hired')) return fail('Another candidate is already recorded as hired for this vacancy') // BR-RW-03
      const job = jobById(a.jobId)!
      setS((st) => notify(log(patchApp(st, appId, { stage: 'Decision', decision, decidedAt: now() }, `Decision: ${decision}${note ? ` · ${note}` : ''}`), 'Hiring decision recorded', `${appId}: ${decision}`), [a.seekerId],
        decision === 'Hired' ? `Congratulations! You have been selected for “${job.title}” at ${job.company}.` : `A decision has been made on “${job.title}”: you were not selected this time.`, `/applications/${appId}`)) // FR-RW-05
      return ok
    },

    markNoticesRead() { setS((st) => ({ ...st, notices: st.notices.map((n) => (n.userId === user?.id ? { ...n, read: true } : n)) })) },

    // ---------- Data protection (C3, S8)
    exportMyData() {
      if (!user) return ''
      const { passwordHash: _ph, ...profile } = user // eslint-disable-line @typescript-eslint/no-unused-vars
      setS((st) => log(st, 'Personal data exported', user.email))
      return JSON.stringify({ exportedAt: now(), profile, cv: cvOf(user.id) ?? null, applications: s.apps.filter((a) => a.seekerId === user.id), notifications: s.notices.filter((n) => n.userId === user.id) }, null, 2)
    },
    deleteMyAccount(): Result {
      if (!user || user.role !== 'seeker') return fail('Only job seekers can self-delete; staff accounts are managed by an administrator')
      const id = user.id
      setS((st) => log({
        ...st,
        users: st.users.map((u) => (u.id === id ? { ...u, name: 'Deleted user', email: `deleted-${id.toLowerCase()}@invalid`, passwordHash: '!', active: false } : u)),
        cvs: st.cvs.filter((c) => c.userId !== id),
        apps: st.apps.map((a) => (a.seekerId === id ? { ...a, cover: '[erased]', shared: [], status: a.status === 'Active' && a.stage !== 'Decision' ? 'Withdrawn' : a.status } : a)),
        notices: st.notices.filter((n) => n.userId !== id),
      }, 'Account erased (right to erasure)', id))
      setSession(null)
      return ok
    },

    // ---------- Backup & restore (NFR-REL-02/03)
    createBackup() { const g = need('admin'); if (g) return g; snapshot('manual'); setS((st) => log(st, 'Backup created', 'Manual snapshot')); return ok },
    restoreBackup(id: string): Result {
      const g = need('admin'); if (g) return g
      const b = backups.find((x) => x.id === id)
      if (!b) return fail('Backup not found')
      try {
        const data = JSON.parse(b.data)
        if (!isState(data)) return fail('Backup is corrupted or from an incompatible version')
        snapshot('manual')
        setS(log(data, 'Backup restored', `${b.id} from ${fmtTime(b.at)}`))
        return ok
      } catch { return fail('Backup could not be read') }
    },
    importData(json: string): Result {
      const g = need('admin'); if (g) return g
      try {
        const data = JSON.parse(json)
        if (!isState(data)) return fail('File is not a valid RwandaHire export (version 3)')
        if (!data.users.some((u) => u.id === user!.id && u.role === 'admin')) return fail('Import would remove your administrator account; aborting')
        snapshot('manual')
        setS(log(data, 'Data imported', `${data.users.length} users, ${data.jobs.length} vacancies, ${data.apps.length} applications`))
        return ok
      } catch { return fail('File is not valid JSON') }
    },
    deleteBackup(id: string) { setBackups((b) => b.filter((x) => x.id !== id)) },
    logExport(what: string) { setS((st) => log(st, 'Data exported', what)) },
    resetDemo() { localStorage.removeItem(KEY); setS(seed()); setSession(null) },
  }
}

type Store = ReturnType<typeof useStoreImpl>
const Ctx = createContext<Store | null>(null)
export function StoreProvider({ children }: { children: ReactNode }) {
  return <Ctx.Provider value={useStoreImpl()}>{children}</Ctx.Provider>
}
export const useStore = () => useContext(Ctx)!
