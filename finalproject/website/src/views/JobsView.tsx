import { useMemo } from 'react'
import { useSearchParams } from 'react-router'
import { useStore, isOpen, EMPLOYMENT_TYPES } from '../lib/store'
import JobCard from '../components/JobCard'
import { Empty } from '../components/ui'

const PAGE = 6

export default function JobsView() {
  const { state } = useStore()
  const [params, setParams] = useSearchParams() // filters live in the URL so searches are shareable
  const q = params.get('q') ?? ''
  const loc = params.get('loc') ?? ''
  const type = params.get('type') ?? 'All'
  const sort = params.get('sort') ?? 'newest'
  const page = Math.max(1, Number(params.get('page') ?? 1))
  const update = (k: string, v: string) => { const p = new URLSearchParams(params); v && v !== 'All' ? p.set(k, v) : p.delete(k); if (k !== 'page') p.delete('page'); setParams(p, { replace: true }) }

  const openJobs = state.jobs.filter(isOpen) // FR-JP-04
  const filtered = useMemo(() => openJobs
    .filter((j) => (type === 'All' || j.type === type) && `${j.title} ${j.company} ${j.qualifications}`.toLowerCase().includes(q.toLowerCase()) && j.location.toLowerCase().includes(loc.toLowerCase()))
    .sort((a, b) => (sort === 'closing' ? a.closingDate.localeCompare(b.closingDate) : sort === 'title' ? a.title.localeCompare(b.title) : b.publishDate.localeCompare(a.publishDate))),
  [openJobs, q, loc, type, sort])
  const pages = Math.max(1, Math.ceil(filtered.length / PAGE))
  const shown = filtered.slice((Math.min(page, pages) - 1) * PAGE, Math.min(page, pages) * PAGE)
  const companies = new Set(openJobs.map((j) => j.company)).size

  return (
    <>
      <section className="grid gap-8 border-b border-foreground py-12 lg:grid-cols-[1.3fr_1fr] lg:items-end lg:py-16">
        <div>
          <p className="font-mono text-xs uppercase tracking-wider text-primary">{openJobs.length} open vacancies · {companies} employers</p>
          <h1 className="mt-4 text-[clamp(2.5rem,6vw,5rem)] font-semibold leading-[0.95] tracking-[-0.03em]">Every vacancy.<br />One place to apply.</h1>
        </div>
        <p className="text-[17px] leading-relaxed text-muted">Vacancies published in a standard format, applications acknowledged instantly, and every step of the hiring workflow visible to you.</p>
      </section>

      <form role="search" onSubmit={(e) => e.preventDefault()} className="grid gap-3 py-6 md:grid-cols-[1.4fr_1fr_180px]">
        <input value={q} onChange={(e) => update('q', e.target.value)} placeholder="Job title, company or skill" aria-label="Search by title, company or skill" className="border border-foreground bg-white px-4 py-3 outline-none focus:ring-2 focus:ring-foreground/10" />
        <input value={loc} onChange={(e) => update('loc', e.target.value)} placeholder="Location (e.g. Remote, Berlin)" aria-label="Filter by location" className="border border-foreground bg-white px-4 py-3 outline-none focus:ring-2 focus:ring-foreground/10" />
        <select value={sort} onChange={(e) => update('sort', e.target.value)} aria-label="Sort" className="border border-foreground bg-white px-3 py-3 text-sm">
          <option value="newest">Newest first</option><option value="closing">Closing soonest</option><option value="title">Title A–Z</option>
        </select>
      </form>
      <div className="flex flex-wrap items-center gap-1.5 pb-6">
        {['All', ...EMPLOYMENT_TYPES].map((t) => (
          <button key={t} onClick={() => update('type', t)} aria-pressed={type === t} className={`border px-3 py-1.5 text-sm transition ${type === t ? 'border-foreground bg-foreground text-white' : 'border-border bg-white hover:border-foreground'}`}>{t}</button>
        ))}
        <span className="ml-auto font-mono text-xs text-muted">{filtered.length} result{filtered.length === 1 ? '' : 's'}</span>
      </div>

      <div className="grid gap-5 sm:grid-cols-2 lg:grid-cols-3">
        {shown.map((j) => <JobCard key={j.id} job={j} />)}
        {!filtered.length && <div className="col-span-full"><Empty>No open vacancies match your search. <button onClick={() => setParams({})} className="font-semibold text-foreground underline">Clear filters</button></Empty></div>}
      </div>

      {pages > 1 && (
        <nav aria-label="Pagination" className="mt-10 flex items-center justify-center gap-1">
          <button disabled={page <= 1} onClick={() => update('page', String(page - 1))} className="border border-border bg-white px-3 py-2 text-sm disabled:opacity-40">← Prev</button>
          {Array.from({ length: pages }, (_, i) => i + 1).map((p) => (
            <button key={p} onClick={() => update('page', String(p))} aria-current={p === page ? 'page' : undefined} className={`min-w-10 border px-3 py-2 font-mono text-sm ${p === page ? 'border-foreground bg-foreground text-white' : 'border-border bg-white'}`}>{p}</button>
          ))}
          <button disabled={page >= pages} onClick={() => update('page', String(page + 1))} className="border border-border bg-white px-3 py-2 text-sm disabled:opacity-40">Next →</button>
        </nav>
      )}
    </>
  )
}
