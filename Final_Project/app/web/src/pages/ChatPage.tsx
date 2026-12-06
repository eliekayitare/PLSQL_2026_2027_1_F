// "Ask the system": a chat with the HBOPAMS assistant. Data answers come from the approved reporting
// views (run read-only in Oracle); the SQL and rows are shown under each data answer.
import { useEffect, useRef, useState, type FormEvent } from "react";
import type { Row } from "../api";
import { Button, Card, Table, inputStyle } from "../ui";

type Message =
  | { role: "user"; text: string }
  | { role: "assistant"; text: string; kind: string; sql: string | null; rows: Row[] };

const examples = [
  "Hi! What can you do?",
  "Explain the whole system to me",
  "How many beds are available right now?",
  "Which 5 wards had the highest occupancy in the last 12 months?",
  "Which forecast method is more accurate?",
];

export default function ChatPage() {
  const [input, setInput] = useState("");
  const [messages, setMessages] = useState<Message[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const bottom = useRef<HTMLDivElement>(null);

  // Scroll to the newest message. (Braces: an effect may only return a clean-up function.)
  useEffect(() => {
    bottom.current?.scrollIntoView({ behavior: "smooth", block: "nearest" });
  }, [messages, busy]);

  const send = async (text: string) => {
    if (text.trim() === "" || busy) return;
    // The last 3 exchanges go with the question, so follow-ups like "and in 2020?" work.
    const history = messages.slice(-6).map((m) => ({ role: m.role, content: m.text }));
    setMessages((list) => [...list, { role: "user", text }]);
    setInput("");
    setBusy(true);
    setError(null);
    try {
      const response = await fetch("/api/chat", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ question: text, history }),
      });
      const body = await response.json();
      if (!response.ok) throw new Error(body.error ?? `HTTP ${response.status}`);
      setMessages((list) => [...list, { role: "assistant", text: body.answer, kind: body.kind, sql: body.sql, rows: body.rows }]);
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
    }
  };

  const submit = (event: FormEvent) => {
    event.preventDefault();
    send(input);
  };

  return (
    <Card title="Ask the system"
      note="Chat with the HBOPAMS assistant about beds, occupancy, wards, forecasts or how the system works. It reads only approved reporting views and cannot change any data.">
      <div className="max-h-[60vh] min-h-48 space-y-3 overflow-y-auto rounded-xl border border-line bg-surface-2 p-3">
        {messages.length === 0 && (
          <p className="text-sm text-muted">Say hi, or try one of the examples below.</p>
        )}
        {messages.map((m, i) =>
          m.role === "user" ? (
            <div key={i} className="flex justify-end">
              <p className="max-w-[80%] rounded-2xl rounded-br-sm bg-accent px-3 py-2 text-sm text-white">{m.text}</p>
            </div>
          ) : (
            <div key={i} className="flex justify-start">
              <div className="max-w-[85%] rounded-2xl rounded-bl-sm border border-line bg-surface px-3 py-2 text-sm shadow-sm fade-in">
                <p className="whitespace-pre-line">{m.text}</p>
                {m.sql && (
                  <details className="mt-2">
                    <summary className="cursor-pointer text-xs text-muted">How this answer was found</summary>
                    <pre className="mt-2 overflow-x-auto rounded-lg bg-surface-2 p-2 text-xs">{m.sql}</pre>
                    {m.rows.length > 0 && (
                      <div className="mt-2">
                        <Table rows={m.rows} columns={Object.keys(m.rows[0]).map((k) => [k, k] as [string, string])} />
                      </div>
                    )}
                  </details>
                )}
              </div>
            </div>
          ),
        )}
        {busy && <p className="animate-pulse text-sm text-muted">The assistant is thinking… (it writes a query, runs it read-only in Oracle, then answers)</p>}
        <div ref={bottom} />
      </div>

      {error && <p className="mt-3 rounded-xl border border-bad-line bg-bad-bg px-3 py-2 text-sm text-bad-ink">{error}</p>}

      <form onSubmit={submit} className="mt-3 flex gap-2">
        <input value={input} onChange={(e) => setInput(e.target.value)} maxLength={500}
          placeholder="Type a message, e.g. hey, or: which ward will be the fullest next month?" className={inputStyle} />
        <Button type="submit">{busy ? "…" : "Send"}</Button>
      </form>
      <div className="mt-3 flex flex-wrap gap-2">
        {examples.map((text) => (
          <button key={text} onClick={() => send(text)} disabled={busy}
            className="rounded-full border border-line bg-surface px-3 py-1 text-xs text-ink transition hover:border-accent hover:bg-accent-soft disabled:opacity-50">
            {text}
          </button>
        ))}
      </div>
    </Card>
  );
}
