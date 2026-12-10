import { useState, type FormEvent } from 'react'
import { useStore, todayISO, type EmploymentType, type Job } from '../lib/store'
import { Alert, Button, Field, inputCls, Modal } from './ui'

const TYPES: EmploymentType[] = ['Full-time', 'Part-time', 'Contract', 'Internship']

export default function VacancyModal({ job, onClose }: { job?: Job; onClose: () => void }) {
  const store = useStore()
  const [f, setF] = useState({
    title: job?.title ?? '', description: job?.description ?? '', qualifications: job?.qualifications ?? '',
    location: job?.location ?? '', type: job?.type ?? ('Full-time' as EmploymentType), closingDate: job?.closingDate ?? '', salary: job?.salary ?? '',
  })
  const [touched, setTouched] = useState(false)
  const [error, setError] = useState('')
  const publish = job?.publishDate ?? todayISO()

  const e: Record<string, string> = {}
  if (f.title.trim().length < 3) e.title = 'Job title is required'
  if (f.description.trim().length < 30) e.description = 'Description must be at least 30 characters'
  if (f.qualifications.trim().length < 5) e.qualifications = 'List the required qualifications'
  if (!f.location.trim()) e.location = 'Location is required'
  if (f.salary && !/\d/.test(f.salary)) e.salary = 'Include an amount, e.g. €60–75k'
  if (!f.closingDate) e.closingDate = 'Closing date is required'
  else if (f.closingDate <= publish) e.closingDate = 'Closing date must be later than the publish date'
  const show = (k: string) => (touched ? e[k] : undefined)
  const set = (k: keyof typeof f) => (ev: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement | HTMLSelectElement>) => setF({ ...f, [k]: ev.target.value })

  const submit = (ev: FormEvent) => {
    ev.preventDefault(); setTouched(true)
    if (Object.keys(e).length) return
    const r = store.saveJob({ ...f, title: f.title.trim(), description: f.description.trim(), qualifications: f.qualifications.trim(), location: f.location.trim(), salary: f.salary.trim() }, job?.id)
    if (!r.ok) return setError(r.error)
    onClose()
  }

  return (
    <Modal wide title={job ? 'Edit vacancy' : 'Create vacancy'} eyebrow={`${store.user!.company ?? store.user!.name} · publish date ${publish}`} onClose={onClose}>
      <form onSubmit={submit} noValidate className="grid gap-5 sm:grid-cols-2">
        <div className="sm:col-span-2"><Field label="Job title *" error={show('title')}><input className={inputCls(show('title'))} value={f.title} onChange={set('title')} /></Field></div>
        <div className="sm:col-span-2"><Field label="Description *" error={show('description')}><textarea className={`${inputCls(show('description'))} min-h-24`} value={f.description} onChange={set('description')} /></Field></div>
        <div className="sm:col-span-2"><Field label="Required qualifications *" error={show('qualifications')}><textarea className={`${inputCls(show('qualifications'))} min-h-20`} value={f.qualifications} onChange={set('qualifications')} placeholder="e.g. 3+ years React; BSc Computer Science" /></Field></div>
        <Field label="Location *" error={show('location')}><input className={inputCls(show('location'))} value={f.location} onChange={set('location')} placeholder="Berlin · Hybrid" /></Field>
        <Field label="Employment type *"><select className={inputCls()} value={f.type} onChange={set('type')}>{TYPES.map((t) => <option key={t}>{t}</option>)}</select></Field>
        <div className=""><Field label="Closing date *" hint="Vacancy closes automatically after this date" error={show('closingDate')}><input type="date" min={publish} className={inputCls(show('closingDate'))} value={f.closingDate} onChange={set('closingDate')} /></Field></div>
        <div><Field label="Salary range" hint="Shown on the job card, e.g. €60–75k" error={show('salary')}><input className={inputCls(show('salary'))} value={f.salary} onChange={set('salary')} /></Field></div>
        {error && <div className="sm:col-span-2"><Alert>{error}</Alert></div>}
        <Button className="py-3.5 text-base sm:col-span-2">{job ? 'Save changes' : 'Publish vacancy'}</Button>
      </form>
    </Modal>
  )
}
