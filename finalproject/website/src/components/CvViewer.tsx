import { useEffect } from 'react'
import { useStore, fmtDate, type Application } from '../lib/store'
import { Alert, Modal } from './ui'

/** Displays an applicant's CV restricted to the fields they chose to share (FR-CV-03/04/05). */
export default function CvViewer({ app, onClose }: { app: Application; onClose: () => void }) {
  const store = useStore()
  const allowed = store.canViewCv(app)
  const seeker = store.userById(app.seekerId)!
  const cv = store.cvOf(app.seekerId)
  const job = store.jobById(app.jobId)
  useEffect(() => { if (allowed && store.user!.id !== app.seekerId) store.logCvAccess(app) }, []) // eslint-disable-line react-hooks/exhaustive-deps

  const rows: [string, string | undefined, boolean][] = [
    ['Email', seeker.email, true], ['Headline', cv?.headline, true], ['Summary', cv?.summary, true], ['Skills', cv?.skills, true],
    ['Phone', cv?.phone, app.shared.includes('phone')], ['Location', cv?.location, app.shared.includes('location')],
    ['LinkedIn', cv?.linkedin, app.shared.includes('linkedin')], ['Experience', cv?.experience, app.shared.includes('experience')],
    ['Education', cv?.education, app.shared.includes('education')],
  ]
  return (
    <Modal wide title={allowed ? seeker.name : 'Access denied'} eyebrow={`CV · ${app.id} · ${job?.title ?? ''}`} onClose={onClose}>
      {!allowed || !cv ? (
        <Alert>You are not authorised to view this CV.</Alert>
      ) : (
        <div className="space-y-5">
          <dl className="divide-y divide-border border-y border-foreground">
            {rows.map(([k, v, vis]) => (
              <div key={k} className="grid gap-1 py-3 sm:grid-cols-[140px_1fr]">
                <dt className="font-mono text-[11px] uppercase tracking-wider text-muted">{k}</dt>
                <dd className="whitespace-pre-line text-[15px]">{vis ? v || '—' : <span className="text-muted italic">Not shared by applicant</span>}</dd>
              </div>
            ))}
          </dl>
          <div>
            <p className="font-mono text-[11px] uppercase tracking-wider text-muted">Cover letter · {fmtDate(app.date)}</p>
            <p className="mt-2 whitespace-pre-line text-[15px] leading-relaxed">{app.cover}</p>
          </div>
          <p className="font-mono text-[10px] uppercase tracking-wider text-muted">This access has been recorded in the audit log.</p>
        </div>
      )}
    </Modal>
  )
}
