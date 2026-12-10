import { useEffect, useRef, useState, type FormEvent } from 'react'

type Message = { role: 'user' | 'assistant'; text: string }

export default function AiChat() {
  const [open, setOpen] = useState(false)
  const [question, setQuestion] = useState('')
  const [busy, setBusy] = useState(false)
  const [messages, setMessages] = useState<Message[]>([
    { role: 'assistant', text: 'Hello! Ask me about historical skill demand, Rwanda employment statistics, recruitment results or predictions. I answer using the RwandaHire database.' },
  ])
  const end = useRef<HTMLDivElement>(null)
  const pending = useRef(false)
  useEffect(() => { if (open) end.current?.scrollIntoView({ block: 'nearest' }) }, [open, messages, busy])

  async function send(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const text = question.trim()
    if (!text || pending.current) return
    pending.current = true
    setBusy(true)
    setQuestion('')
    setMessages(prev => [...prev, { role: 'user', text }])
    try {
      const response = await fetch('/api/ai', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ question: text }),
        signal: AbortSignal.timeout(330000),
      })
      if (!response.ok) throw new Error('AI unavailable')
      const data = await response.json()
      if (typeof data.answer !== 'string' || !data.answer.trim()) throw new Error('Invalid response')
      setMessages(prev => [...prev, { role: 'assistant', text: data.answer }])
    } catch {
      setMessages(prev => [...prev, { role: 'assistant', text: 'The AI service could not retrieve an answer. Please check that the local AI backend, Ollama and Oracle are running, then try again.' }])
    } finally {
      pending.current = false
      setBusy(false)
    }
  }

  return (
    <aside className="fixed bottom-5 right-5 z-[55]" aria-label="RwandaHire AI">
      {open && <section className="mb-3 flex h-[min(520px,calc(100dvh-105px))] w-[min(390px,calc(100vw-40px))] flex-col border border-foreground bg-background shadow-2xl" aria-label="AI chat">
        <header className="flex items-center justify-between gap-3 bg-foreground px-4 py-3 text-white">
          <div><h2 className="font-bold">RwandaHire AI</h2><p className="text-xs text-white/70">Your intelligent recruitment assistant</p></div>
          <button type="button" onClick={() => setOpen(false)} aria-label="Close chat" className="px-2 py-1 text-xl hover:bg-white/15">×</button>
        </header>
        <div className="flex-1 space-y-3 overflow-y-auto p-4" role="log" aria-live="polite" aria-label="Chat messages">
          {messages.map((message, i) => <div key={i} className={`flex ${message.role === 'user' ? 'justify-end' : 'justify-start'}`}>
            <div className={`max-w-[90%] whitespace-pre-wrap break-words px-3 py-2 text-sm leading-relaxed ${message.role === 'user' ? 'bg-primary text-white' : 'border border-border bg-white text-foreground'}`}>{message.text}</div>
          </div>)}
          {busy && <p role="status" className="text-sm text-muted">Retrieving database information…</p>}
          <div ref={end} />
        </div>
        <form onSubmit={send} className="border-t border-border p-3">
          <label htmlFor="rwandahire-ai-question" className="sr-only">Ask a question</label>
          <div className="flex items-end gap-2">
            <textarea id="rwandahire-ai-question" rows={2} maxLength={1000} value={question} onChange={e => setQuestion(e.target.value)} placeholder="Ask a database question…" className="min-w-0 flex-1 resize-none border border-border bg-white p-2 text-sm focus:outline-primary" />
            <button type="submit" disabled={busy || !question.trim()} className="bg-primary px-4 py-3 text-sm font-semibold text-white hover:bg-primary-dark disabled:opacity-50">Send</button>
          </div>
          <p className="mt-2 text-[11px] text-muted">Historical and synthetic data are identified in answers. Do not enter private information.</p>
        </form>
      </section>}
      <div className="flex justify-end"><button type="button" onClick={() => setOpen(v => !v)} aria-expanded={open} className="border border-foreground bg-foreground px-4 py-3 text-sm font-semibold text-white shadow-lg hover:bg-primary">{open ? 'Close AI chat' : 'Ask RwandaHire AI'}</button></div>
    </aside>
  )
}
