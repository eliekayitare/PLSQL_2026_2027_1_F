import { useState } from 'react'
import { Link } from 'react-router'
import { useStore, fmtDate } from '../lib/store'
import { Empty, PageHead, StageBar, StatusPill } from '../components/ui'

const FILTERS = ['Active', 'Closed', 'All'] as const

export default function SeekerApplications() {
  const store = useStore()
  const [filter, setFilter] = useState<(typeof FILTERS)[number]>('Active')
  const all = store.state.apps.filter((a) => a.seekerId === store.user!.id)
  const isActive = (a: (typeof all)[number]) => a.status === 'Active' && a.stage !== 'Decision'
  const mine = all.filter((a) => filter === 'All' || (filter === 'Active' ? isActive(a) : !isActive(a)))
  return (
    <section className="py-12">
      <PageHead eyebrow={`${all.filter(isActive).length} in progress`} title="My applications">
        <div className="flex border border-foreground">
          {FILTERS.map((f) => <button key={f} onClick={() => setFilter(f)} className={`px-4 py-2 text-sm font-semibold ${filter === f ? 'bg-foreground text-white' : ''}`}>{f}</button>)}
        </div>
      </PageHead>
      <div className="mt-2 divide-y divide-border">
        {!mine.length && <div className="mt-6"><Empty>No applications here. <Link to="/" className="font-semibold text-primary underline">Browse vacancies</Link></Empty></div>}
        {mine.map((a) => {
          const j = store.jobById(a.jobId)!
          return (
            <Link key={a.id} to={`/applications/${a.id}`} className="group grid gap-4 py-6 md:grid-cols-[1.4fr_0.8fr_1.6fr_24px] md:items-center">
              <div><p className="font-semibold group-hover:text-primary">{j.title}</p><p className="text-sm text-muted">{j.company} · applied {fmtDate(a.date)}</p></div>
              <div className="space-y-1"><p className="font-mono text-sm">{a.id}</p><StatusPill app={a} /></div>
              <div>
                <StageBar app={a} />
                {a.interview && a.stage === 'Interview' && <p className="mt-2 text-sm">Interview <strong>{fmtDate(a.interview.date)} · {a.interview.time}</strong> ({a.interview.mode})</p>}
              </div>
              <span className="hidden text-muted group-hover:text-primary md:block">→</span>
            </Link>
          )
        })}
      </div>
    </section>
  )
}
