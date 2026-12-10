// Local website adapter for the already-tested RwandaHire AI assistant.
// Run from the website directory: node server/ai-server.cjs
const http = require('node:http');
const { askQuestion } = require('../../ai/assistant.cjs');
const port = 3001;
let busy = false;
const origins = new Set(['http://127.0.0.1:8443', 'http://localhost:8443']);

function send(res, status, payload) {
    if (res.destroyed) return;
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
    res.end(JSON.stringify(payload));
}

if (!process.env.RWANDAHIRE_AI_PASSWORD) {
    console.error('Set RWANDAHIRE_AI_PASSWORD in this terminal before starting the server.');
    process.exit(1);
}

const server = http.createServer(async (req, res) => {
    if (req.headers.origin && !origins.has(req.headers.origin)) {
        return send(res, 403, { error: 'Origin not allowed.' });
    }
    if (req.url !== '/api/ai' || req.method !== 'POST') {
        return send(res, 404, { error: 'Not found.' });
    }
    if (!/^application\/json(?:;|$)/i.test(req.headers['content-type'] || '')) {
        return send(res, 415, { error: 'JSON required.' });
    }
    const chunks = [];
    let bytes = 0;
    try {
        for await (const chunk of req) {
            bytes += chunk.length;
            if (bytes > 16384) {
                send(res, 413, { error: 'Request too large.' });
                return;
            }
            chunks.push(chunk);
        }
        let data;
        try { data = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { return send(res, 400, { error: 'Invalid JSON.' }); }
        const question = data?.question;
        if (typeof question !== 'string' || !question.trim() || question.length > 1000) {
            return send(res, 400, { error: 'Enter a question of 1 to 1000 characters.' });
        }
        if (busy) return send(res, 503, { error: 'AI is busy. Try again.' });
        busy = true;
        try {
            const answer = await askQuestion(question.trim());
            if (typeof answer !== 'string' || !answer.trim()) throw new Error('Empty answer');
            send(res, 200, { answer });
        } catch (error) {
            console.error('AI request failed:', error.message);
            send(res, 503, { error: 'AI or database unavailable.' });
        } finally { busy = false; }
    } catch {
        send(res, 400, { error: 'Invalid request.' });
    }
});
server.listen(port, '127.0.0.1', () => console.log(`RwandaHire AI API: http://127.0.0.1:${port}/api/ai`));
