/**
 * Client-side CV import: extracts text from an uploaded file (any format we can read in the browser)
 * and maps it onto the CV profile fields with heuristics. Nothing leaves the browser and the file is not stored.
 */
export type CvFields = { headline: string; summary: string; skills: string; phone: string; location: string; linkedin: string; experience: string; education: string }
export type CvImport = { fields: Partial<CvFields>; format: string }

export const MAX_CV_BYTES = 10 * 1024 * 1024

// ---------- Text extraction

const decodeEntities = (s: string) =>
  s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n)).replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16))).replace(/&amp;/g, '&')

async function pdfText(buf: ArrayBuffer) {
  const pdfjs = await import('pdfjs-dist')
  const worker = (await import('pdfjs-dist/build/pdf.worker.min.mjs?url')).default
  pdfjs.GlobalWorkerOptions.workerSrc = worker
  const doc = await pdfjs.getDocument({ data: new Uint8Array(buf) }).promise
  const out: string[] = []
  for (let p = 1; p <= doc.numPages; p++) {
    const content = await (await doc.getPage(p)).getTextContent()
    let line = ''
    let lastY: number | null = null
    for (const it of content.items) {
      if (!('str' in it)) continue
      const y = it.transform[5]
      if (lastY !== null && Math.abs(y - lastY) > 2 && line) { out.push(line); line = '' }
      line += (line && !line.endsWith(' ') && it.str && !it.str.startsWith(' ') ? ' ' : '') + it.str
      lastY = y
      if (it.hasEOL) { out.push(line); line = ''; lastY = null }
    }
    if (line) out.push(line)
  }
  return out.join('\n')
}

/** Minimal ZIP reader (central directory + native DecompressionStream) for DOCX / ODT / Pages-style containers. */
async function zipEntry(buf: ArrayBuffer, names: string[]) {
  const v = new DataView(buf)
  let eocd = -1
  for (let i = buf.byteLength - 22; i >= Math.max(0, buf.byteLength - 66000); i--) if (v.getUint32(i, true) === 0x06054b50) { eocd = i; break }
  if (eocd < 0) return null
  let p = v.getUint32(eocd + 16, true)
  const count = v.getUint16(eocd + 10, true)
  const dec = new TextDecoder()
  for (let n = 0; n < count && v.getUint32(p, true) === 0x02014b50; n++) {
    const method = v.getUint16(p + 10, true), size = v.getUint32(p + 20, true)
    const nameLen = v.getUint16(p + 28, true), extra = v.getUint16(p + 30, true), comment = v.getUint16(p + 32, true)
    const local = v.getUint32(p + 42, true)
    const name = dec.decode(new Uint8Array(buf, p + 46, nameLen))
    if (names.includes(name)) {
      const start = local + 30 + v.getUint16(local + 26, true) + v.getUint16(local + 28, true)
      const data = new Uint8Array(buf, start, size)
      if (method === 0) return dec.decode(data)
      if (method !== 8) return null
      const stream = new Blob([data]).stream().pipeThrough(new DecompressionStream('deflate-raw'))
      return await new Response(stream).text()
    }
    p += 46 + nameLen + extra + comment
  }
  return null
}

function xmlToText(xml: string) {
  return decodeEntities(
    xml.replace(/<w:tab\/>|<text:tab\/>/g, '\t').replace(/<w:br\/>|<text:line-break\/>/g, '\n')
      .replace(/<\/w:p>|<\/text:p>|<\/text:h>|<\/a:p>/g, '\n').replace(/<[^>]+>/g, ''),
  )
}

function rtfToText(rtf: string) {
  return rtf.replace(/\\par[d]?/g, '\n').replace(/\\'([0-9a-f]{2})/gi, (_, h) => String.fromCharCode(parseInt(h, 16)))
    .replace(/\{\\\*[^{}]*\}/g, '').replace(/\\[a-z]+-?\d* ?/gi, '').replace(/[{}]/g, '')
}

function htmlToText(html: string) {
  const doc = new DOMParser().parseFromString(html.replace(/<(br|\/p|\/div|\/li|\/h[1-6]|\/tr)[^>]*>/gi, '$&\n'), 'text/html')
  doc.querySelectorAll('script,style').forEach((n) => n.remove())
  return doc.body.textContent ?? ''
}

/** Last resort for legacy binaries (.doc, .wps…): pull readable 8-bit and UTF-16LE runs. */
function binaryStrings(buf: ArrayBuffer) {
  const b = new Uint8Array(buf)
  const runs: string[] = []
  const scan = (step: number, offset: number) => {
    let cur = ''
    for (let i = offset; i < b.length; i += step) {
      const c = b[i]
      const ok = (c >= 32 && c < 127) || c === 9 || c === 10 || c === 13 || (c >= 0xc0 && step === 1)
      if (ok && (step === 1 || b[i + 1] === 0)) cur += c === 13 ? '\n' : String.fromCharCode(c)
      else { if (cur.replace(/\s/g, '').length >= 6 && /[a-z]{3}/i.test(cur)) runs.push(cur); cur = '' }
    }
  }
  scan(2, 0); scan(2, 1)
  if (runs.join('').length < 200) scan(1, 0)
  return runs.join('\n')
}

export async function extractText(file: File): Promise<{ text: string; format: string }> {
  const buf = await file.arrayBuffer()
  const head = new Uint8Array(buf.slice(0, 8))
  const ext = (file.name.split('.').pop() ?? '').toLowerCase()
  const sig = String.fromCharCode(...head)

  if (sig.startsWith('%PDF')) return { text: await pdfText(buf), format: 'PDF' }
  if (sig.startsWith('PK\u0003\u0004')) {
    const docx = await zipEntry(buf, ['word/document.xml'])
    if (docx) return { text: xmlToText(docx), format: 'Word' }
    const odt = await zipEntry(buf, ['content.xml'])
    if (odt) return { text: xmlToText(odt), format: 'OpenDocument' }
    throw new Error('This archive does not contain a readable document.')
  }
  if (file.type.startsWith('image/') || /^(png|jpe?g|gif|webp|heic|bmp|tiff?)$/.test(ext))
    throw new Error('Scanned images can’t be read in the browser. Upload the CV as PDF, Word or text instead.')
  if (sig.startsWith('{\\rtf')) return { text: rtfToText(new TextDecoder().decode(buf)), format: 'RTF' }
  if (head[0] === 0xd0 && head[1] === 0xcf) return { text: binaryStrings(buf), format: 'Legacy Word' }

  const raw = new TextDecoder().decode(buf)
  const binary = (raw.match(/\uFFFD|\u0000/g)?.length ?? 0) > raw.length * 0.05
  if (binary) return { text: binaryStrings(buf), format: ext.toUpperCase() || 'Binary' }
  if (/^(html?|xhtml)$/.test(ext) || /^\s*<(!doctype|html)/i.test(raw)) return { text: htmlToText(raw), format: 'HTML' }
  if (ext === 'json') {
    try { return { text: JSON.stringify(JSON.parse(raw), null, 1).replace(/[{}[\]",]/g, '').replace(/^\s*(\w+):/gm, '\n$1\n'), format: 'JSON' } } catch { /* fall through to plain text */ }
  }
  return { text: raw, format: ext.toUpperCase() || 'Text' }
}

// ---------- Heuristic field mapping

type Section = 'summary' | 'experience' | 'education' | 'skills' | 'other'
const HEADINGS: [Section, RegExp][] = [
  ['summary', /^(professional |personal |career |executive )?(summary|profile|about( me)?|objective|overview|introduction)$/],
  ['experience', /^(professional |work |relevant |employment |career )?(experience|history|employment( history)?|work history|career history|positions held)$/],
  ['education', /^(education|academic( background| qualifications)?|qualifications|education (and|&) training|studies)$/],
  ['skills', /^((key|core|technical|professional|hard|soft) )?(skills|competencies|expertise|technologies|tech stack|tools)( (and|&) (tools|technologies|competencies))?$/],
  ['other', /^(languages|certifications?|certificates|licen[cs]es|projects|interests|hobbies|references|awards|achievements|publications|volunteer(ing)?|contact( details| information)?|personal (details|information)|activities|courses|training)$/],
]
const BULLET = /^[•·▪●◦‣\-–—*>]\s*/
const DATE = /\b(19|20)\d{2}\b|\bpresent\b|\bcurrent\b|\bnow\b/i

function headingOf(line: string): { sec: Section; rest: string } | null {
  const m = line.match(/^([A-Za-z &/]{3,40}?)\s*[:\-–]?\s*(.*)$/)
  for (const [sec, re] of HEADINGS) {
    const whole = line.replace(/[:\s]+$/, '').toLowerCase()
    if (re.test(whole)) return { sec, rest: '' }
    if (m && m[2] && line.includes(':') && re.test(m[1].trim().toLowerCase())) return { sec, rest: m[2] }
  }
  return null
}

function groupRoles(lines: string[]) {
  const roles: string[] = []
  let cur: string[] = []
  const flush = () => { if (cur.length) roles.push(cur.join(' · ').slice(0, 180)); cur = [] }
  const hasBullets = lines.some((l) => BULLET.test(l))
  const hasDates = lines.some((l) => DATE.test(l))
  for (const l of lines) {
    if (BULLET.test(l)) { flush(); continue }
    if (!hasBullets) {
      if (!hasDates) { roles.push(l.slice(0, 180)); continue }
      // Without bullets, an entry usually ends on the line carrying its dates.
      cur.push(l); if (DATE.test(l)) flush(); continue
    }
    // Two date-bearing lines in a row usually mean a new role started.
    if (cur.length && DATE.test(l) && cur.some((c) => DATE.test(c)) && cur.length >= 2) flush()
    cur.push(l)
  }
  flush()
  return roles.filter((r) => r.length > 2).join('\n')
}

export function parseCv(text: string): Partial<CvFields> {
  const lines = text.replace(/\r/g, '').split('\n').map((l) => l.replace(/\s+/g, ' ').trim()).filter(Boolean)
  const out: Partial<CvFields> = {}

  const all = lines.join('\n')
  const li = all.match(/(https?:\/\/)?([a-z]{2,3}\.)?linkedin\.com\/[^\s,;|)]+/i)
  if (li) out.linkedin = (li[0].startsWith('http') ? li[0] : `https://${li[0]}`).replace(/[.]+$/, '')
  for (const m of all.matchAll(/\+?\(?\d[\d\s().-]{6,20}\d/g)) {
    const digits = m[0].replace(/\D/g, '')
    if (digits.length >= 8 && digits.length <= 15 && !/^(19|20)\d{2}\D+(19|20)\d{2}$/.test(m[0].trim())) {
      out.phone = m[0].replace(/[().]/g, ' ').replace(/\s+/g, ' ').trim(); break
    }
  }

  const header: string[] = []
  const secs: Record<Section, string[]> = { summary: [], experience: [], education: [], skills: [], other: [] }
  let current: Section | null = null
  for (const l of lines) {
    const h = l.length <= 60 ? headingOf(l) : null
    if (h) { current = h.sec; if (h.rest) secs[current].push(h.rest); continue }
    if (current) secs[current].push(l)
    else header.push(l)
  }

  // Location: explicit label, or a "City, Country" segment in the header block.
  const labelled = all.match(/^(location|address|based in|city)\s*[:\-]\s*(.+)$/im)
  const isContact = (s: string) => /@|linkedin|https?:|www\.|\d{4,}/i.test(s)
  if (labelled) out.location = labelled[2].trim().slice(0, 80)
  else {
    const cityRe = /^[A-ZÀ-Ý][\p{L}.' -]{1,30},\s*[A-ZÀ-Ý][\p{L}.' -]{1,30}$/u
    out.location = header.slice(0, 8).flatMap((l) => l.split(/\s*[|•·◦;]\s*|\t/)).map((s) => s.trim()).find((s) => cityRe.test(s) && !isContact(s))
  }

  // Headline: first plausible header line after the name that isn't contact info.
  const headCandidates = header.slice(1, 6).filter((l) => !isContact(l) && l !== out.location && l.length >= 3 && l.length <= 90 && !/^(phone|tel|email|e-mail|mobile)\b/i.test(l))
  const headline = headCandidates.find((l) => l.split(' ').length <= 12)
  if (headline) out.headline = headline.replace(/\s*[|•·]\s*$/, '')

  const summary = secs.summary.length ? secs.summary : header.slice(1).filter((l) => l.length > 60 && !isContact(l))
  if (summary.length) out.summary = summary.map((l) => l.replace(BULLET, '')).join(' ').slice(0, 1200)

  if (secs.skills.length) {
    const items = secs.skills.flatMap((l) => l.replace(BULLET, '').replace(/^[^:,]{2,30}:\s*/, '').split(/\s*[,;|•·\t]\s*|\s{2,}|\s+\/\s+/))
    const uniq = [...new Map(items.map((s) => s.replace(/[.]$/, '').trim()).filter((s) => s.length >= 1 && s.length <= 40).map((s) => [s.toLowerCase(), s])).values()]
    if (uniq.length) out.skills = uniq.slice(0, 30).join(', ')
  }
  if (secs.experience.length) out.experience = groupRoles(secs.experience)
  if (secs.education.length) out.education = groupRoles(secs.education)
  if (!out.headline && out.experience) out.headline = out.experience.split('\n')[0].split(' · ').slice(0, 2).join(' · ').slice(0, 90)

  return Object.fromEntries(Object.entries(out).filter(([, v]) => v && v.trim())) as Partial<CvFields>
}

export async function importCv(file: File): Promise<CvImport> {
  if (file.size > MAX_CV_BYTES) throw new Error('File is larger than 10 MB.')
  if (!file.size) throw new Error('This file is empty.')
  const { text, format } = await extractText(file)
  if (text.replace(/\s/g, '').length < 40) throw new Error(`We couldn’t find readable text in this ${format} file. It may be scanned or protected — try another format.`)
  return { fields: parseCv(text), format }
}
