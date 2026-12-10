import { Link, useParams } from 'react-router'
import { useStore, fmtDate, isOpen, daysBetween, todayISO } from '../lib/store'
import { useUI } from '../lib/ui'
import JobCard from '../components/JobCard'
import { Alert, Button } from '../components/ui'
import NotFound from './NotFound'

export default function JobDetail() {
  const { id } = useParams()
  const { state, user, jobById } = useStore()
  const ui = useUI()
  const job = jobById(id!)
  if (!job) return <NotFound />
  const open = isOpen(job)
  const mine = user && state.apps.find((a) => a.jobId === job.id && a.seekerId === user.id && a.status === 'Active')
  const similar = state.jobs.filter((j) => j.id !== job.id && isOpen(j) && (j.type === job.type || j.company === job.company)).slice(0, 3)
  const share = () => { navigator.clipboard?.writeText(window.location.href); ui.toast('Link copied to clipboard', 'info') }

  return (
    <article className="py-10">
      <Link to="/" className="font-mono text-xs uppercase tracking-wider text-muted hover:text-foreground">← All vacancies</Link>
      <div className="mt-6 grid gap-10 lg:grid-cols-[1fr_320px]">
        <div>
          <p className="font-mono text-xs uppercase tracking-wider text-primary">{job.company} · {job.id}</p>
          <h1 className="mt-3 text-[clamp(2rem,4.5vw,3.5rem)] font-semibold leading-[1] tracking-[-0.02em]">{job.title}</h1>
          {!open && <div className="mt-6"><Alert tone="info">This vacancy closed on {fmtDate(job.closedAt ?? job.closingDate)} and is no longer accepting applications.</Alert></div>}
          <section className="mt-10 border-t border-foreground pt-6">
            <h2 className="font-mono text-[11px] uppercase tracking-wider text-muted">About the role</h2>
            <p className="mt-3 max-w-2xl whitespace-pre-line text-[17px] leading-relaxed">{job.description}</p>
          </section>
          <section className="mt-10 border-t border-foreground pt-6">
            <h2 className="font-mono text-[11px] uppercase tracking-wider text-muted">Required qualifications</h2>
            <ul className="mt-3 space-y-2">
              {job.qualifications.split('\n').filter(Boolean).map((q) => <li key={q} className="flex gap-3 text-[16px]"><span className="mt-2.5 size-1.5 shrink-0 bg-primary" />{q}</li>)}
            </ul>
          </section>
        </div>
        <aside className="h-fit border border-foreground bg-card p-6 lg:sticky lg:top-24">
          <dl className="divide-y divide-border text-sm">
            {[['Location', job.location], ['Employment type', job.type], ['Salary', job.salary], ['Published', fmtDate(job.publishDate)], ['Closing date', `${fmtDate(job.closingDate)}${open ? ` · ${daysBetween(todayISO(), job.closingDate)}d left` : ''}`]].map(([k, v]) => (
              <div key={k} className="flex justify-between gap-4 py-2.5"><dt className="text-muted">{k}</dt><dd className="text-right font-medium">{v}</dd></div>
            ))}
          </dl>
          <div className="mt-6 space-y-2">
            {!open ? null : user && user.role !== 'seeker' ? (
              <p className="text-sm text-muted">Only job seeker accounts can apply.</p>
            ) : mine ? (
              <Link to={`/applications/${mine.id}`} className="block bg-ok px-5 py-3.5 text-center text-sm font-semibold text-white">✓ Applied · track status →</Link>
            ) : (
              <Button onClick={() => ui.openApply(job)} className="w-full py-3.5 text-base">Apply for this role →</Button>
            )}
            <Button variant="quiet" onClick={share} className="w-full">Copy link</Button>
          </div>
        </aside>
      </div>
      {similar.length > 0 && (
        <section className="mt-16">
          <h2 className="border-b border-foreground pb-3 text-xl font-semibold">Similar vacancies</h2>
          <div className="mt-5 grid gap-5 sm:grid-cols-2 lg:grid-cols-3">{similar.map((j) => <JobCard key={j.id} job={j} />)}</div>
        </section>
      )}
    </article>
  )
}
