import { Link, useParams } from 'react-router'
import { useStore, fmtDate, fmtTime } from '../lib/store'
import { useUI } from '../lib/ui'
import { Button, StageBar, StatusPill } from '../components/ui'
import NotFound from './NotFound'

const FIELD_LABEL: Record<string, string> = { phone: 'Phone', location: 'Location', linkedin: 'LinkedIn', experience: 'Experience', education: 'Education' }

export default function ApplicationDetail() {
  const { id } = useParams()
  const store = useStore()
  const ui = useUI()
  const app = store.appById(id!)
  if (!app || app.seekerId !== store.user!.id) return <NotFound /> // never confirm existence of someone else's application
  const job = store.jobById(app.jobId)!
  const canWithdraw = app.status === 'Active' && app.stage !== 'Decision'
  const withdraw = () => {
    if (!confirm(`Withdraw application ${app.id}? This cannot be undone.`)) return
    const r = store.withdraw(app.id)
    ui.toast(r.ok ? `Application ${app.id} withdrawn` : r.error, r.ok ? 'ok' : 'error')
  }
  const addToCalendar = () => {
    if (!app.interview) return
    const d = app.interview.date.replace(/-/g, '') + 'T' + app.interview.time.replace(':', '') + '00'
    const ics = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'BEGIN:VEVENT', `UID:${app.id}@rwandahire`, `DTSTART:${d}`, `SUMMARY:Interview · ${job.title} (${job.company})`, `DESCRIPTION:${app.interview.mode}`, 'END:VEVENT', 'END:VCALENDAR'].join('\r\n')
    const a = Object.assign(document.createElement('a'), { href: URL.createObjectURL(new Blob([ics], { type: 'text/calendar' })), download: `interview-${app.id}.ics` })
    a.click()
  }

  return (
    <section className="py-10">
      <Link to="/applications" className="font-mono text-xs uppercase tracking-wider text-muted hover:text-foreground">← My applications</Link>
      <div className="mt-6 flex flex-wrap items-end justify-between gap-4 border-b border-foreground pb-6">
        <div>
          <p className="font-mono text-xs uppercase tracking-wider text-primary">{app.id} · applied {fmtDate(app.date)}</p>
          <h1 className="mt-2 text-4xl font-semibold tracking-tight"><Link to={`/jobs/${job.id}`} className="hover:text-primary">{job.title}</Link></h1>
          <p className="mt-1 text-muted">{job.company} · {job.location}</p>
        </div>
        <StatusPill app={app} />
      </div>

      <div className="mt-8 grid gap-10 lg:grid-cols-[1fr_320px]">
        <div className="space-y-10">
          <div className="bg-card p-6"><StageBar app={app} /></div>

          {app.interview && app.stage === 'Interview' && (
            <div className="flex flex-wrap items-center justify-between gap-4 border-l-4 border-primary bg-card p-6">
              <div>
                <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Upcoming interview</p>
                <p className="mt-1 text-2xl font-semibold">{fmtDate(app.interview.date)} · {app.interview.time}</p>
                <p className="text-sm text-muted">{app.interview.mode}</p>
              </div>
              <Button variant="quiet" onClick={addToCalendar}>Add to calendar (.ics)</Button>
            </div>
          )}

          <div>
            <h2 className="font-mono text-[11px] uppercase tracking-wider text-muted">Timeline</h2>
            <ol className="mt-4 border-l border-foreground">
              {[...app.history].reverse().map((h, i) => (
                <li key={i} className="relative pb-6 pl-6 last:pb-0">
                  <span className={`absolute -left-[5px] top-1.5 size-2.5 ${i === 0 ? 'bg-primary' : 'bg-foreground'}`} />
                  <p className="font-semibold">{h.label}</p>
                  <p className="font-mono text-xs text-muted">{fmtTime(h.at)} · {h.by === 'Applicant' ? 'You' : 'Recruitment team'}</p>
                </li>
              ))}
            </ol>
          </div>
        </div>

        <aside className="space-y-6">
          <div className="border border-border bg-card p-5 text-sm">
            <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Shared with {job.company}</p>
            <p className="mt-2">Name, email, headline, summary, skills{app.shared.length ? `, ${app.shared.map((k) => FIELD_LABEL[k].toLowerCase()).join(', ')}` : ''}.</p>
          </div>
          <div className="border border-border bg-card p-5 text-sm">
            <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Cover letter</p>
            <p className="mt-2 whitespace-pre-line leading-relaxed">{app.cover}</p>
          </div>
          {canWithdraw && <Button variant="ghost" onClick={withdraw} className="w-full hover:border-primary hover:bg-primary">Withdraw application</Button>}
        </aside>
      </div>
    </section>
  )
}
