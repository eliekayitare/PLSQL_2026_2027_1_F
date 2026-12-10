import { useState } from 'react'
import { useStore, STAGES, type Application } from '../lib/store'
import AppRow from '../components/AppRow'
import CvViewer from '../components/CvViewer'
import InterviewModal from '../components/InterviewModal'
import { Alert, Empty, PageHead } from '../components/ui'

const btn = 'px-3 py-1.5 text-xs font-semibold transition'

export default function OfficerQueue() {
  const store = useStore()
  const [job, setJob] = useState('all')
  const [stage, setStage] = useState<string>('Active')
  const [cv, setCv] = useState<Application | null>(null)
  const [iv, setIv] = useState<Application | null>(null)
  const [msg, setMsg] = useState<{ tone: 'ok' | 'error'; text: string } | null>(null)
  const run = (r: { ok: boolean; error?: string }, text: string) => setMsg(r.ok ? { tone: 'ok', text } : { tone: 'error', text: r.error! })

  const list = store.state.apps.filter((a) => (job === 'all' || a.jobId === job)
    && (stage === 'All' || (stage === 'Active' ? a.status === 'Active' && a.stage !== 'Decision' : a.stage === stage)))

  return (
    <section className="py-12">
      <PageHead eyebrow="Recruitment officer" title="Screening queue" />
      <div className="mt-6 flex flex-wrap gap-3">
        <select value={job} onChange={(e) => setJob(e.target.value)} className="border border-foreground bg-white px-3 py-2 text-sm" aria-label="Filter by vacancy">
          <option value="all">All vacancies</option>
          {store.state.jobs.map((j) => <option key={j.id} value={j.id}>{j.title} · {j.company}</option>)}
        </select>
        <div className="flex flex-wrap gap-1.5">
          {['Active', ...STAGES, 'All'].map((s) => (
            <button key={s} onClick={() => setStage(s)} className={`border px-3 py-2 text-sm ${stage === s ? 'border-foreground bg-foreground text-white' : 'border-border bg-white hover:border-foreground'}`}>
              {s} <span className="font-mono text-xs opacity-60">{store.state.apps.filter((a) => (s === 'All' ? true : s === 'Active' ? a.status === 'Active' && a.stage !== 'Decision' : a.stage === s)).length}</span>
            </button>
          ))}
        </div>
      </div>
      {msg && <div className="mt-4"><Alert tone={msg.tone}>{msg.text}</Alert></div>}
      <div className="mt-6 space-y-2">
        {list.map((a) => (
          <AppRow key={a.id} app={a} onViewCv={() => setCv(a)}>
            {a.status === 'Active' && a.stage === 'Submitted' && <>
              <button onClick={() => run(store.shortlist(a.id), `${a.id} shortlisted — applicant notified.`)} className={`${btn} bg-foreground text-white hover:bg-primary`}>Shortlist</button>
              <button onClick={() => { const why = prompt('Reason for screening out (shared in the audit log, e.g. "Missing required qualification"):'); if (why?.trim()) run(store.screenOut(a.id, why.trim()), `${a.id} screened out — applicant notified.`) }} className={`${btn} border border-border bg-white hover:border-primary hover:text-primary`}>Screen out</button>
            </>}
            {a.status === 'Active' && a.stage === 'Shortlisted' && <button onClick={() => setIv(a)} className={`${btn} bg-primary text-white hover:bg-primary-dark`}>Schedule interview</button>}
            {a.status === 'Active' && a.stage === 'Interview' && <span className="self-center font-mono text-[11px] uppercase text-muted">Awaiting hiring manager</span>}
          </AppRow>
        ))}
        {!list.length && <Empty>No applications in this view.</Empty>}
      </div>
      {cv && <CvViewer app={cv} onClose={() => setCv(null)} />}
      {iv && <InterviewModal app={iv} onClose={() => { setIv(null) }} />}
    </section>
  )
}
