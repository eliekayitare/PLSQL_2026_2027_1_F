import { Link } from 'react-router'
import { useStore, fmtDate, daysBetween, todayISO, type Job } from '../lib/store'
import { useUI } from '../lib/ui'
import { Button } from './ui'

export default function JobCard({ job }: { job: Job }) {
  const { state, user } = useStore()
  const ui = useUI()
  const mine = user && state.apps.find((a) => a.jobId === job.id && a.seekerId === user.id && a.status === 'Active')
  const left = daysBetween(todayISO(), job.closingDate)
  return (
    <article className="group relative flex flex-col border-t-2 border-foreground bg-card p-6 transition hover:-translate-y-0.5 hover:shadow-[0_12px_30px_-12px_rgba(0,0,0,0.25)]">
      <div className="flex items-center justify-between font-mono text-[11px] uppercase tracking-wider text-muted">
        <span>{job.company}</span>
        <span className={left <= 7 ? 'text-primary' : ''}>{left === 0 ? 'Closes today' : `${left}d left`}</span>
      </div>
      <h3 className="mt-4 text-xl font-semibold leading-snug tracking-tight">
        <Link to={`/jobs/${job.id}`} className="after:absolute after:inset-0 group-hover:text-primary">{job.title}</Link>
      </h3>
      <p className="mt-2 line-clamp-3 flex-1 text-[15px] leading-relaxed text-muted">{job.description}</p>
      <dl className="mt-5 grid grid-cols-3 gap-2 border-y border-border py-3 text-xs">
        {[['Location', job.location], ['Type', job.type], ['Salary', job.salary]].map(([k, v]) => (
          <div key={k} className="min-w-0"><dt className="font-mono text-[10px] uppercase tracking-wider text-muted">{k}</dt><dd className="mt-0.5 truncate font-medium" title={v}>{v}</dd></div>
        ))}
      </dl>
      <div className="relative z-10 mt-5 flex items-center justify-between gap-3">
        <span className="font-mono text-[11px] text-muted">Posted {fmtDate(job.publishDate)}</span>
        {user && user.role !== 'seeker' ? null : mine ? (
          <Link to={`/applications/${mine.id}`} className="text-sm font-semibold text-ok">✓ Applied →</Link>
        ) : (
          <Button onClick={() => ui.openApply(job)} className="px-4 py-2">Apply now</Button>
        )}
      </div>
    </article>
  )
}
