import { useState } from 'react'
import { useNavigate, useParams } from 'react-router'
import { download } from '../lib/crypto'
import { useStore, fmtDate, isOpen, type Application, type Job } from '../lib/store'
import AppRow from '../components/AppRow'
import CvViewer from '../components/CvViewer'
import VacancyModal from '../components/VacancyModal'
import { Alert, Button, Empty, PageHead } from '../components/ui'

export default function EmployerVacancies() {
  const store = useStore()
  const [editing, setEditing] = useState<Job | 'new' | null>(null)
  const navigate = useNavigate()
  const selected = useParams().id ?? null
  const setSelected = (id: string | null) => navigate(id ? `/vacancies/${id}` : '/vacancies')
  const [cv, setCv] = useState<Application | null>(null)
  const [msg, setMsg] = useState('')
  const mine = store.state.jobs.filter((j) => j.employerId === store.user!.id) // BR-JP-03
  const apps = store.state.apps.filter((a) => a.jobId === selected)

  return (
    <section className="py-12">
      <PageHead eyebrow={store.user!.company ?? 'Employer'} title="My vacancies"><Button onClick={() => setEditing('new')}>+ Create vacancy</Button></PageHead>
      {msg && <div className="mt-4"><Alert tone="ok">{msg}</Alert></div>}
      <div className="mt-6 overflow-x-auto">
        <table className="w-full min-w-[720px] text-left text-sm">
          <thead className="font-mono text-[11px] uppercase tracking-wider text-muted">
            <tr className="border-b border-foreground">{['Vacancy', 'Type', 'Published', 'Closes', 'Status', 'Applicants', ''].map((h) => <th key={h} className="py-3 pr-4 font-normal">{h}</th>)}</tr>
          </thead>
          <tbody className="divide-y divide-border">
            {mine.map((j) => {
              const open = isOpen(j)
              const count = store.state.apps.filter((a) => a.jobId === j.id).length
              return (
                <tr key={j.id} className={selected === j.id ? 'bg-white' : ''}>
                  <td className="py-4 pr-4"><p className="font-semibold">{j.title}</p><p className="font-mono text-[11px] text-muted">{j.id} · {j.location}</p></td>
                  <td className="pr-4">{j.type}</td>
                  <td className="pr-4">{fmtDate(j.publishDate)}</td>
                  <td className="pr-4">{fmtDate(j.closingDate)}</td>
                  <td className="pr-4"><span className={`px-2 py-0.5 font-mono text-[11px] uppercase ${open ? 'bg-ok text-white' : 'bg-border'}`}>{open ? 'Open' : j.closed ? 'Closed' : 'Expired'}</span></td>
                  <td className="pr-4"><button onClick={() => setSelected(selected === j.id ? null : j.id)} className="font-semibold underline underline-offset-2">{count} →</button></td>
                  <td className="whitespace-nowrap text-right">
                    {open && <>
                      <button onClick={() => setEditing(j)} className="mr-2 border border-border bg-white px-3 py-1.5 text-xs font-semibold hover:border-foreground">Edit</button>
                      <button onClick={() => { if (confirm(`Close “${j.title}”? It will stop accepting applications.`)) { store.closeJob(j.id); setMsg(`${j.title} closed.`) } }} className="border border-border bg-white px-3 py-1.5 text-xs font-semibold hover:border-primary hover:text-primary">Close</button>
                    </>}
                  </td>
                </tr>
              )
            })}
          </tbody>
        </table>
        {!mine.length && <Empty>You haven’t published any vacancies yet.</Empty>}
      </div>

      {selected && (
        <div className="mt-10">
          <div className="flex flex-wrap items-end justify-between gap-3 border-b border-foreground pb-3">
            <h2 className="text-xl font-semibold">Applicants · {store.jobById(selected)?.title}</h2>
            <button className="border border-foreground px-3 py-1.5 text-xs font-semibold hover:bg-foreground hover:text-white" onClick={() => {
              const rows = [['Application', 'Candidate', 'Applied', 'Stage', 'Status'], ...apps.map((a) => [a.id, store.userById(a.seekerId)?.name ?? '', a.date, a.stage, a.decision ?? a.status])]
              download(`applicants-${selected}.csv`, rows.map((r) => r.map((c) => `"${String(c).replace(/"/g, '""')}"`).join(',')).join('\n'), 'text/csv'); store.logExport(`Applicants CSV for ${selected}`)
            }}>Export CSV</button>
          </div>
          <div className="mt-4 space-y-2">
            {apps.map((a) => <AppRow key={a.id} app={a} onViewCv={() => setCv(a)} />)}
            {!apps.length && <Empty>No applications yet.</Empty>}
          </div>
          <p className="mt-3 text-xs text-muted">Screening, interviews and decisions are handled by RwandaHire recruitment officers and hiring managers.</p>
        </div>
      )}
      {editing && <VacancyModal job={editing === 'new' ? undefined : editing} onClose={() => setEditing(null)} />}
      {cv && <CvViewer app={cv} onClose={() => setCv(null)} />}
    </section>
  )
}
