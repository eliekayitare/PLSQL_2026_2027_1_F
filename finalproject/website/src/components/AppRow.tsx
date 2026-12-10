import type { ReactNode } from 'react'
import { useStore, fmtDate, type Application } from '../lib/store'
import { StageBar, StatusPill } from './ui'

export default function AppRow({ app, onViewCv, children }: { app: Application; onViewCv: () => void; children?: ReactNode }) {
  const store = useStore()
  const seeker = store.userById(app.seekerId)
  const job = store.jobById(app.jobId)
  return (
    <div className="grid gap-4 bg-card p-5 md:grid-cols-[1.3fr_1fr_1.3fr_auto] md:items-center">
      <div>
        <p className="font-semibold">{seeker?.name}</p>
        <p className="text-sm text-muted">{job?.title ?? 'Removed vacancy'} · {job?.company}</p>
        <p className="mt-1 font-mono text-[11px] text-muted">{app.id} · {fmtDate(app.date)}</p>
      </div>
      <div className="space-y-2">
        <StatusPill app={app} />
        {app.interview && <p className="text-xs text-muted">Interview {fmtDate(app.interview.date)} · {app.interview.time} · {app.interview.mode}</p>}
      </div>
      <StageBar app={app} />
      <div className="flex flex-wrap gap-2 md:justify-end">
        <button onClick={onViewCv} className="border border-border bg-white px-3 py-1.5 text-xs font-semibold hover:border-foreground">View CV</button>
        {children}
      </div>
    </div>
  )
}
