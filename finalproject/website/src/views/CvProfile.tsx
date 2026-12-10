import { useRef, useState, type FormEvent } from 'react'
import { useStore, fmtTime } from '../lib/store'
import { importCv, type CvFields } from '../lib/cvParse'
import { Alert, Button, Field, inputCls, PageHead, PHONE_RE } from '../components/ui'

const LABELS: Record<keyof CvFields, string> = { headline: 'Headline', summary: 'Summary', skills: 'Skills', phone: 'Phone', location: 'Location', linkedin: 'LinkedIn', experience: 'Experience', education: 'Education' }
type ImportState = { status: 'idle' } | { status: 'reading'; name: string } | { status: 'done'; name: string; format: string; filled: (keyof CvFields)[] } | { status: 'error'; name: string; message: string }

function CvUpload({ state, onFile }: { state: ImportState; onFile: (f: File) => void }) {
  const input = useRef<HTMLInputElement>(null)
  const [over, setOver] = useState(false)
  const reading = state.status === 'reading'
  return (
    <div
      onDragOver={(e) => { e.preventDefault(); setOver(true) }}
      onDragLeave={() => setOver(false)}
      onDrop={(e) => { e.preventDefault(); setOver(false); const f = e.dataTransfer.files[0]; if (f && !reading) onFile(f) }}
      className={`relative flex flex-col gap-4 border border-dashed p-6 transition sm:flex-row sm:items-center sm:justify-between ${over ? 'border-primary bg-primary/5' : 'border-foreground/40 bg-white'}`}
    >
      <div className="flex items-start gap-4">
        <span className={`flex h-11 w-11 shrink-0 items-center justify-center border ${reading ? 'animate-pulse border-primary text-primary' : 'border-foreground'}`} aria-hidden>
          <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.6"><path d="M10 13V3M6 7l4-4 4 4M3 13v4h14v-4" /></svg>
        </span>
        <div>
          <p className="font-mono text-[11px] uppercase tracking-wider text-primary">Fastest way to start</p>
          <p className="mt-1 text-lg font-semibold tracking-tight">{reading ? `Reading ${state.name}…` : 'Upload your CV and we’ll fill this in'}</p>
          <p className="mt-1 text-sm text-muted">PDF, Word, OpenDocument, RTF, HTML, text and more. Up to 10 MB. Read in your browser — the file itself is not stored.</p>
        </div>
      </div>
      <input ref={input} type="file" className="sr-only" onChange={(e) => { const f = e.target.files?.[0]; if (f) onFile(f); e.target.value = '' }} />
      <Button type="button" variant="dark" disabled={reading} onClick={() => input.current?.click()} className="shrink-0">{reading ? 'Reading…' : 'Choose file'}</Button>
    </div>
  )
}

export default function CvProfile() {
  const store = useStore()
  const existing = store.cvOf(store.user!.id)
  const [f, setF] = useState({
    headline: existing?.headline ?? '', summary: existing?.summary ?? '', skills: existing?.skills ?? '', phone: existing?.phone ?? '',
    location: existing?.location ?? '', linkedin: existing?.linkedin ?? '', experience: existing?.experience ?? '', education: existing?.education ?? '',
  })
  const [touched, setTouched] = useState(false)
  const [saved, setSaved] = useState(false)
  const [imp, setImp] = useState<ImportState>({ status: 'idle' })
  const [sourceFile, setSourceFile] = useState(existing?.sourceFile)
  const filled = imp.status === 'done' ? imp.filled : []
  const hint = (k: keyof CvFields, base?: string) => (filled.includes(k) ? [base, 'from your CV'].filter(Boolean).join(' · ') : base)
  const e: Record<string, string> = {}
  if (f.headline.trim().length < 3) e.headline = 'Add a professional headline'
  if (f.summary.trim().length < 30) e.summary = 'Summary must be at least 30 characters'
  if (!f.skills.trim()) e.skills = 'List at least one skill'
  if (f.phone && !PHONE_RE.test(f.phone.trim())) e.phone = 'Use 8–16 digits, e.g. +49 151 2345678'
  if (f.linkedin && !/^https?:\/\/(www\.)?linkedin\.com\/.+/i.test(f.linkedin)) e.linkedin = 'Must be a linkedin.com URL'
  const show = (k: string) => (touched ? e[k] : undefined)
  const set = (k: keyof typeof f) => (ev: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => { setF({ ...f, [k]: ev.target.value }); setSaved(false) }

  const onFile = async (file: File) => {
    setImp({ status: 'reading', name: file.name }); setSaved(false)
    try {
      const { fields, format } = await importCv(file)
      const keys = Object.keys(fields) as (keyof CvFields)[]
      if (!keys.length) throw new Error('We read the file but couldn’t recognise any CV sections. Fill in the form manually.')
      setF((prev) => ({ ...prev, ...fields }))
      setSourceFile(file.name)
      setTouched(true)
      setImp({ status: 'done', name: file.name, format, filled: keys })
    } catch (err) {
      setImp({ status: 'error', name: file.name, message: err instanceof Error ? err.message : 'This file could not be read.' })
    }
  }

  const submit = (ev: FormEvent) => {
    ev.preventDefault(); setTouched(true)
    if (Object.keys(e).length) return
    const r = store.saveCv({ ...(Object.fromEntries(Object.entries(f).map(([k, v]) => [k, v.trim()])) as typeof f), sourceFile })
    setSaved(r.ok)
  }

  return (
    <section className="py-12">
      <PageHead eyebrow={existing ? `Last updated ${fmtTime(existing.updatedAt)}` : 'Not created yet'} title="My CV profile" />
      <div className="mt-8 grid gap-10 lg:grid-cols-[1fr_280px]">
        <form onSubmit={submit} noValidate className="grid content-start gap-5 sm:grid-cols-2">
          <div className="space-y-3 sm:col-span-2">
            <CvUpload state={imp} onFile={onFile} />
            {imp.status === 'done' && (
              <Alert tone="info">
                Filled {imp.filled.length} field{imp.filled.length === 1 ? '' : 's'} from <strong>{imp.name}</strong> ({imp.format}): {imp.filled.map((k) => LABELS[k]).join(', ')}.
                {' '}{(Object.keys(LABELS) as (keyof CvFields)[]).some((k) => !imp.filled.includes(k)) && <>Not found: {(Object.keys(LABELS) as (keyof CvFields)[]).filter((k) => !imp.filled.includes(k)).map((k) => LABELS[k]).join(', ')}. </>}
                Review everything below, then save.
              </Alert>
            )}
            {imp.status === 'error' && <Alert>{imp.name}: {imp.message}</Alert>}
          </div>
          <div className="sm:col-span-2"><Field label="Professional headline *" hint={hint('headline')} error={show('headline')}><input className={inputCls(show('headline'))} value={f.headline} onChange={set('headline')} placeholder="e.g. Backend engineer · 6 yrs" /></Field></div>
          <div className="sm:col-span-2"><Field label="Summary *" hint={hint('summary')} error={show('summary')}><textarea className={`${inputCls(show('summary'))} min-h-24`} value={f.summary} onChange={set('summary')} /></Field></div>
          <div className="sm:col-span-2"><Field label="Skills *" hint={hint('skills', 'Comma separated')} error={show('skills')}><input className={inputCls(show('skills'))} value={f.skills} onChange={set('skills')} /></Field></div>
          <Field label="Phone" hint={hint('phone', 'Optional')} error={show('phone')}><input className={inputCls(show('phone'))} type="tel" value={f.phone} onChange={set('phone')} /></Field>
          <Field label="Location" hint={hint('location', 'Optional')}><input className={inputCls()} value={f.location} onChange={set('location')} /></Field>
          <div className="sm:col-span-2"><Field label="LinkedIn" hint={hint('linkedin', 'Optional')} error={show('linkedin')}><input className={inputCls(show('linkedin'))} value={f.linkedin} onChange={set('linkedin')} placeholder="https://linkedin.com/in/…" /></Field></div>
          <div className="sm:col-span-2"><Field label="Work experience" hint={hint('experience', 'One role per line')}><textarea className={`${inputCls()} min-h-28`} value={f.experience} onChange={set('experience')} /></Field></div>
          <div className="sm:col-span-2"><Field label="Education" hint={hint('education', 'Optional')}><textarea className={`${inputCls()} min-h-20`} value={f.education} onChange={set('education')} /></Field></div>
          {saved && <div className="sm:col-span-2"><Alert tone="ok">CV profile saved.</Alert></div>}
          <Button className="py-3.5 text-base sm:col-span-2">{existing ? 'Save changes' : 'Create CV profile'}</Button>
        </form>
        <aside className="space-y-4 text-sm text-muted lg:border-l lg:border-border lg:pl-8">
          <p className="font-mono text-[11px] uppercase tracking-wider text-foreground">Your data, your call</p>
          <p>You keep one CV profile, reused for every application.</p>
          <p>Upload an existing CV to pre-fill the form. Text is extracted on your device and only the fields you save are kept{sourceFile ? <> — last import: <span className="text-foreground">{sourceFile}</span></> : null}.</p>
          <p>Name, email, headline, summary and skills are always shared. You choose which optional details to include each time you apply.</p>
          <p>Only the employer of a vacancy you applied to, and RwandaHire recruitment staff, can view it. Every view is logged.</p>
        </aside>
      </div>
    </section>
  )
}
