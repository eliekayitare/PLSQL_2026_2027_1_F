import { useState, type FormEvent } from 'react'
import { useStore, todayISO, type Application } from '../lib/store'
import { Alert, Button, Field, inputCls, Modal } from './ui'

export default function InterviewModal({ app, onClose }: { app: Application; onClose: () => void }) {
  const store = useStore()
  const [f, setF] = useState({ date: '', time: '10:00', mode: 'Video call' })
  const [error, setError] = useState('')
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (!f.date || !f.time) return setError('Choose a date and time')
    const r = store.scheduleInterview(app.id, f)
    if (!r.ok) return setError(r.error)
    onClose()
  }
  return (
    <Modal title="Schedule interview" eyebrow={`${store.userById(app.seekerId)?.name} · ${store.jobById(app.jobId)?.title}`} onClose={onClose}>
      <form onSubmit={submit} noValidate className="grid gap-5 sm:grid-cols-2">
        <Field label="Date *"><input type="date" min={todayISO()} className={inputCls()} value={f.date} onChange={(e) => setF({ ...f, date: e.target.value })} /></Field>
        <Field label="Time *"><input type="time" className={inputCls()} value={f.time} onChange={(e) => setF({ ...f, time: e.target.value })} /></Field>
        <div className="sm:col-span-2"><Field label="Format"><select className={inputCls()} value={f.mode} onChange={(e) => setF({ ...f, mode: e.target.value })}>{['Video call', 'On-site', 'Phone'].map((m) => <option key={m}>{m}</option>)}</select></Field></div>
        <p className="text-sm text-muted sm:col-span-2">The applicant and all hiring managers will be notified.</p>
        {error && <div className="sm:col-span-2"><Alert>{error}</Alert></div>}
        <Button className="py-3.5 sm:col-span-2">Schedule & notify</Button>
      </form>
    </Modal>
  )
}
