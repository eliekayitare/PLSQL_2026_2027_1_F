import { useState, type FormEvent } from 'react'
import { useStore, fmtDate, OPTIONAL_FIELDS, type Application, type Job, type OptionalCvField } from '../lib/store'
import { Alert, Button, Field, inputCls, Modal } from './ui'

const LABEL: Record<OptionalCvField, string> = { phone: 'Phone number', location: 'Location', linkedin: 'LinkedIn profile', experience: 'Work experience', education: 'Education' }

export default function ApplyModal({ job, onClose, onGoToCv }: { job: Job; onClose: () => void; onGoToCv: () => void }) {
  const store = useStore()
  const cv = store.cvOf(store.user!.id)
  const existing = store.state.apps.find((a) => a.jobId === job.id && a.seekerId === store.user!.id && a.status === 'Active')
  const [shared, setShared] = useState<OptionalCvField[]>(OPTIONAL_FIELDS.filter((k) => cv?.[k]))
  const [cover, setCover] = useState('')
  const [consent, setConsent] = useState(false)
  const [touched, setTouched] = useState(false)
  const [error, setError] = useState('')
  const [done, setDone] = useState<Application | null>(null)

  const errors: Record<string, string> = {}
  if (cover.trim().length < 50) errors.cover = `At least 50 characters (${cover.trim().length}/50)`
  if (!consent) errors.consent = 'Consent is required to share your CV with this employer'
  const show = (k: string) => (touched ? errors[k] : undefined)

  const submit = (e: FormEvent) => {
    e.preventDefault(); setTouched(true)
    if (Object.keys(errors).length) return
    const r = store.apply(job.id, shared, cover.trim())
    if (!r.ok) return setError(r.error)
    setDone(r.app)
  }

  if (done)
    return (
      <Modal title="Application received" eyebrow="Acknowledgement" onClose={onClose}>
        <div className="space-y-5">
          <div className="border border-foreground bg-white p-5">
            <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Reference</p>
            <p className="mt-1 font-mono text-3xl text-primary">{done.id}</p>
            <p className="mt-3 text-sm text-muted">{job.title} · {job.company} — submitted {fmtDate(done.date)} · Stage: Submitted</p>
          </div>
          <p className="text-[15px]">An acknowledgement was sent to your notifications and to <strong>{store.user!.email}</strong>. Track progress any time in <strong>My applications</strong>.</p>
          <Button onClick={onClose} variant="dark" className="w-full py-3.5">Done</Button>
        </div>
      </Modal>
    )

  return (
    <Modal title={job.title} eyebrow={`Apply · ${job.company} · closes ${fmtDate(job.closingDate)}`} onClose={onClose}>
      {existing ? (
        <div className="space-y-5">
          <Alert tone="info">You already hold an active application ({existing.id}) for this vacancy. Only one application per vacancy is allowed.</Alert>
          <Button variant="dark" onClick={onClose} className="w-full">Close</Button>
        </div>
      ) : !cv ? (
        <div className="space-y-5">
          <Alert tone="info">You need a CV profile before you can apply. Your profile is stored once and reused for every application.</Alert>
          <Button onClick={onGoToCv} className="w-full py-3.5">Create my CV profile →</Button>
        </div>
      ) : (
        <form onSubmit={submit} noValidate className="space-y-6">
          <section className="border border-border bg-white p-5">
            <div className="flex items-start justify-between gap-3">
              <div>
                <p className="font-semibold">{store.user!.name}</p>
                <p className="text-sm text-muted">{cv.headline} · {store.user!.email}</p>
              </div>
              <button type="button" onClick={onGoToCv} className="text-xs font-semibold underline underline-offset-2">Edit CV</button>
            </div>
            <p className="mt-3 text-sm"><span className="text-muted">Skills:</span> {cv.skills}</p>
            <p className="mt-1 font-mono text-[10px] uppercase tracking-wider text-muted">Always shared: name, email, headline, summary, skills</p>
          </section>

          <Field label="Optional details to share with this employer">
            <div className="grid gap-2 sm:grid-cols-2">
              {OPTIONAL_FIELDS.map((k) => {
                const empty = !cv[k]
                return (
                  <label key={k} className={`flex items-center gap-2.5 border px-3 py-2.5 text-sm normal-case tracking-normal ${empty ? 'border-border text-muted' : shared.includes(k) ? 'border-foreground bg-white' : 'border-border bg-white'}`}>
                    <input type="checkbox" disabled={empty} checked={shared.includes(k)} onChange={(e) => setShared(e.target.checked ? [...shared, k] : shared.filter((x) => x !== k))} className="size-4 accent-primary" />
                    <span className="font-sans text-foreground">{LABEL[k]}</span>{empty && <span className="ml-auto text-xs">not in CV</span>}
                  </label>
                )
              })}
            </div>
          </Field>

          <Field label="Cover letter *" hint={`${cover.length}/1500`} error={show('cover')}>
            <textarea className={`${inputCls(show('cover'))} min-h-32 resize-y`} maxLength={1500} value={cover} onChange={(e) => setCover(e.target.value)} placeholder="Why this role, and what would you bring to it?" />
          </Field>
          <label className="flex gap-3 text-sm">
            <input type="checkbox" checked={consent} onChange={(e) => setConsent(e.target.checked)} className="mt-0.5 size-4 accent-primary" />
            <span>I consent to {job.company} and RwandaHire recruitment staff viewing the CV details selected above for this vacancy only.{show('consent') && <span className="block text-xs font-medium text-primary">↳ {show('consent')}</span>}</span>
          </label>
          {error && <Alert>{error}</Alert>}
          <Button className="w-full py-3.5 text-base">Submit application →</Button>
        </form>
      )}
    </Modal>
  )
}
