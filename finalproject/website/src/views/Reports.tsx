import { useMemo, useState } from 'react'
import { useStore, STAGES, daysBetween, isOpen, todayISO } from '../lib/store'
import { download } from '../lib/crypto'
import { useUI } from '../lib/ui'
import { Button, PageHead } from '../components/ui'

const csv = (rows: (string | number)[][]) => rows.map((r) => r.map((c) => `"${String(c).replace(/"/g, '""')}"`).join(',')).join('\n')

export default function Reports() {
  const store = useStore()
  const ui = useUI()
  const u = store.user!
  const [table, setTable] = useState(false)
  const [hover, setHover] = useState<string | null>(null)

  const { jobs, apps, funnel, weeks, hires, avgHire, perJob } = useMemo(() => {
    const jobs = store.state.jobs.filter((j) => u.role !== 'employer' || j.employerId === u.id)
    const ids = new Set(jobs.map((j) => j.id))
    const apps = store.state.apps.filter((a) => ids.has(a.jobId))
    const reached = (i: number) => apps.filter((a) => STAGES.indexOf(a.stage) >= i).length
    const funnel: { label: string; value: number }[] = STAGES.map((s, i) => ({ label: s, value: reached(i) }))
    funnel.push({ label: 'Hired', value: apps.filter((a) => a.decision === 'Hired').length })
    const now = new Date(todayISO())
    const weeks = Array.from({ length: 8 }, (_, i) => {
      const end = new Date(now); end.setDate(end.getDate() - (7 - i) * 7 + 7)
      const start = new Date(end); start.setDate(start.getDate() - 7)
      const s = start.toISOString().slice(0, 10), e = end.toISOString().slice(0, 10)
      return { label: s.slice(5), value: apps.filter((a) => a.date >= s && a.date < e).length }
    })
    const hires = apps.filter((a) => a.decision === 'Hired' && a.decidedAt).map((a) => {
      const j = store.jobById(a.jobId)!
      return { app: a.id, job: j.title, days: daysBetween(j.publishDate, a.decidedAt!.slice(0, 10)) }
    })
    const avgHire = hires.length ? Math.round(hires.reduce((n, h) => n + h.days, 0) / hires.length) : null
    const perJob = jobs.map((j) => ({ id: j.id, title: j.title, open: isOpen(j), total: apps.filter((a) => a.jobId === j.id).length, hired: apps.filter((a) => a.jobId === j.id && a.decision === 'Hired').length }))
    return { jobs, apps, funnel, weeks, hires, avgHire, perJob }
  }, [store.state, u])

  const exportCsv = () => {
    download(`rwandahire-report-${todayISO()}.csv`, csv([['Vacancy', 'Title', 'Open', 'Applications', 'Hired'], ...perJob.map((p) => [p.id, p.title, p.open ? 'yes' : 'no', p.total, p.hired])]), 'text/csv')
    store.logExport('Recruitment report CSV'); ui.toast('Report exported')
  }
  const maxF = Math.max(1, ...funnel.map((f) => f.value))
  const maxW = Math.max(1, ...weeks.map((w) => w.value))
  const tiles = [
    ['Open vacancies', jobs.filter(isOpen).length],
    ['Applications', apps.length],
    ['In progress', apps.filter((a) => a.status === 'Active' && a.stage !== 'Decision').length],
    ['Avg. time to hire', avgHire === null ? '—' : `${avgHire} d`],
  ] as const

  return (
    <section className="py-12">
      <PageHead eyebrow={u.role === 'employer' ? u.company ?? 'Your vacancies' : 'All vacancies'} title="Recruitment reports">
        <div className="flex gap-2">
          <Button variant="quiet" onClick={() => setTable(!table)}>{table ? 'Show charts' : 'Show as table'}</Button>
          <Button variant="dark" onClick={exportCsv}>Export CSV</Button>
        </div>
      </PageHead>

      <div className="mt-8 grid grid-cols-2 border-l border-t border-foreground lg:grid-cols-4">
        {tiles.map(([k, v]) => (
          <div key={k} className="border-b border-r border-foreground bg-card p-6">
            <p className="font-mono text-[11px] uppercase tracking-wider text-muted">{k}</p>
            <p className="mt-3 text-5xl font-semibold tracking-tight tabular-nums">{v}</p>
          </div>
        ))}
      </div>

      {table ? (
        <div className="mt-10 overflow-x-auto">
          <table className="w-full text-left text-sm">
            <thead className="font-mono text-[11px] uppercase tracking-wider text-muted"><tr className="border-b border-foreground"><th className="py-2">Vacancy</th><th>Status</th><th className="text-right">Applications</th><th className="text-right">Hired</th></tr></thead>
            <tbody className="divide-y divide-border">{perJob.map((p) => <tr key={p.id}><td className="py-2.5"><span className="font-mono text-xs text-muted">{p.id}</span> {p.title}</td><td>{p.open ? 'Open' : 'Closed'}</td><td className="text-right tabular-nums">{p.total}</td><td className="text-right tabular-nums">{p.hired}</td></tr>)}</tbody>
          </table>
          <table className="mt-8 w-full text-left text-sm">
            <thead className="font-mono text-[11px] uppercase tracking-wider text-muted"><tr className="border-b border-foreground"><th className="py-2">Stage reached</th><th className="text-right">Candidates</th></tr></thead>
            <tbody className="divide-y divide-border">{funnel.map((f) => <tr key={f.label}><td className="py-2.5">{f.label}</td><td className="text-right tabular-nums">{f.value}</td></tr>)}</tbody>
          </table>
        </div>
      ) : (
        <div className="mt-10 grid gap-10 lg:grid-cols-2">
          <figure>
            <figcaption className="font-semibold">Pipeline funnel <span className="font-normal text-muted">· candidates reaching each stage</span></figcaption>
            <div className="mt-5 space-y-3">
              {funnel.map((f) => (
                <div key={f.label} className="relative grid grid-cols-[96px_1fr_40px] items-center gap-3 text-sm" onMouseEnter={() => setHover('f' + f.label)} onMouseLeave={() => setHover(null)}>
                  <span className="text-muted">{f.label}</span>
                  <div className="h-6 bg-border/40"><div className="h-full rounded-r bg-primary transition-[width]" style={{ width: `${(f.value / maxF) * 100}%`, opacity: hover && hover !== 'f' + f.label ? 0.45 : 1 }} /></div>
                  <span className="text-right tabular-nums">{f.value}</span>
                  {hover === 'f' + f.label && <span className="absolute -top-8 left-28 z-10 bg-foreground px-2 py-1 text-xs text-white">{f.label}: {f.value} ({apps.length ? Math.round((f.value / apps.length) * 100) : 0}% of applicants)</span>}
                </div>
              ))}
            </div>
          </figure>
          <figure>
            <figcaption className="font-semibold">Applications per week <span className="font-normal text-muted">· last 8 weeks</span></figcaption>
            <div className="mt-5 flex h-52 items-end gap-2 border-b border-foreground">
              {weeks.map((w) => (
                <div key={w.label} className="relative flex h-full flex-1 items-end" onMouseEnter={() => setHover('w' + w.label)} onMouseLeave={() => setHover(null)}>
                  <div className="w-full rounded-t bg-primary" style={{ height: `${(w.value / maxW) * 100}%`, minHeight: w.value ? 2 : 0, opacity: hover && hover !== 'w' + w.label ? 0.45 : 1 }} />
                  {hover === 'w' + w.label && <span className="absolute -top-8 left-1/2 z-10 -translate-x-1/2 whitespace-nowrap bg-foreground px-2 py-1 text-xs text-white">Week of {w.label}: {w.value}</span>}
                </div>
              ))}
            </div>
            <div className="mt-2 flex gap-2 font-mono text-[10px] text-muted">{weeks.map((w) => <span key={w.label} className="flex-1 text-center">{w.label}</span>)}</div>
          </figure>
          <div className="lg:col-span-2">
            <h3 className="font-semibold">Time to hire <span className="font-normal text-muted">· days from publication to hiring decision</span></h3>
            <ul className="mt-3 divide-y divide-border border-y border-border text-sm">
              {hires.map((h) => <li key={h.app} className="flex justify-between py-2.5"><span>{h.job} <span className="font-mono text-xs text-muted">{h.app}</span></span><span className="tabular-nums">{h.days} days</span></li>)}
              {!hires.length && <li className="py-3 text-muted">No hires recorded yet.</li>}
            </ul>
          </div>
        </div>
      )}
    </section>
  )
}
