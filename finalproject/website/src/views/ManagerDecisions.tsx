import { useState } from 'react'
import { useStore, type Application } from '../lib/store'
import AppRow from '../components/AppRow'
import CvViewer from '../components/CvViewer'
import { Alert, Empty, PageHead } from '../components/ui'

export default function ManagerDecisions() {
  const store = useStore()
  const [cv, setCv] = useState<Application | null>(null)
  const [msg, setMsg] = useState<{ tone: 'ok' | 'error'; text: string } | null>(null)
  const pending = store.state.apps.filter((a) => a.status === 'Active' && a.stage === 'Interview')
  const decided = store.state.apps.filter((a) => a.stage === 'Decision')
  const decide = (a: Application, d: 'Hired' | 'Not hired') => {
    const note = prompt(`Record “${d}” for ${store.userById(a.seekerId)?.name}. Add a decision note for the record (required):`)
    if (note === null) return
    if (note.trim().length < 3) return setMsg({ tone: 'error', text: 'A decision note is required for the audit record.' })
    const r = store.recordDecision(a.id, d, note.trim())
    setMsg(r.ok ? { tone: 'ok', text: `Decision recorded for ${a.id}: ${d}. Applicant notified.` } : { tone: 'error', text: r.error })
  }
  return (
    <section className="py-12">
      <PageHead eyebrow="Hiring manager" title="Hiring decisions" />
      {msg && <div className="mt-4"><Alert tone={msg.tone}>{msg.text}</Alert></div>}
      <h2 className="mt-8 font-mono text-xs uppercase tracking-wider text-muted">Awaiting decision · {pending.length}</h2>
      <div className="mt-3 space-y-2">
        {pending.map((a) => (
          <AppRow key={a.id} app={a} onViewCv={() => setCv(a)}>
            <button onClick={() => decide(a, 'Hired')} className="bg-ok px-3 py-1.5 text-xs font-semibold text-white hover:brightness-110">Hire</button>
            <button onClick={() => decide(a, 'Not hired')} className="border border-border bg-white px-3 py-1.5 text-xs font-semibold hover:border-primary hover:text-primary">Not hired</button>
          </AppRow>
        ))}
        {!pending.length && <Empty>No interviewed candidates awaiting a decision.</Empty>}
      </div>
      {decided.length > 0 && <>
        <h2 className="mt-10 font-mono text-xs uppercase tracking-wider text-muted">Decided · {decided.length}</h2>
        <div className="mt-3 space-y-2">{decided.map((a) => <AppRow key={a.id} app={a} onViewCv={() => setCv(a)} />)}</div>
      </>}
      {cv && <CvViewer app={cv} onClose={() => setCv(null)} />}
    </section>
  )
}
