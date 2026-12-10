// RwandaHire local recruitment API. Oracle session state stays on the server.
const http = require('node:http');
const crypto = require('node:crypto');
const db = require('../../ai/node_modules/oracledb');
const cfg = {user:'RWANDAHIRE_APP',password:process.env.RWANDAHIRE_APP_PASSWORD,connectString:'localhost:1521/XEPDB1'};
if (!cfg.password) { console.error('Set RWANDAHIRE_APP_PASSWORD first.'); process.exit(1); }
const sessions = new Map();
const origins = new Set(['http://127.0.0.1:8443','http://localhost:8443']);
const idle = 30*60*1000;
let pendingLogins = 0;
let loginTimes = [];
function send(res, code, value, headers={}) { res.writeHead(code,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff',...headers}); res.end(JSON.stringify(value)); }
function bad(msg) { const e = new Error(msg); e.http = 400; throw e; }
function text(v, max=500, required=true) { if (v == null && !required) return null; if (typeof v!=='string' || v.length>max || (required && !v.trim())) bad('Invalid or missing text field.'); return v.trim() || null; }
function num(v) { if (v==null || v==='') return null; if (typeof v!=='number' || !Number.isFinite(v)) bad('Invalid number.'); return v; }
function date(v) { if (typeof v!=='string' || !/^\d{4}-\d{2}-\d{2}$/.test(v)) bad('Enter a closing date.'); return v; }
async function body(req) { if (!/^application\/json(?:;|$)/i.test(req.headers['content-type']||'')) bad('JSON required.'); let size=0; const chunks=[]; for await (const c of req) { size+=c.length; if(size>262144) bad('Request too large.'); chunks.push(c); } try { const data=JSON.parse(Buffer.concat(chunks).toString()); if(!data || typeof data!=='object'||Array.isArray(data)) bad('Invalid JSON.'); return data; } catch { bad('Invalid JSON.'); } }
async function connect() { const c=await db.getConnection(cfg); c.callTimeout=120000; return c; }
async function read(c,proc,params={}) { const keys=Object.keys(params); const result=await c.execute(`begin rwandahire.website_pkg.${proc}(${keys.map(k=>':'+k).concat(':rows').join(',')}); end;`,{...params,rows:{dir:db.BIND_OUT,type:db.CURSOR}},{outFormat:db.OUT_FORMAT_OBJECT}); const cursor=result.outBinds.rows; try { const rows=await cursor.getRows(proc==='skill_catalog'?20000:500); if(proc==='my_profile') for(const row of rows) if(row.CV_TEXT && typeof row.CV_TEXT.getData==='function') row.CV_TEXT=await row.CV_TEXT.getData(); return rows; } finally { await cursor.close(); } }
async function close(id,s) { sessions.delete(id); try { await s.c.rollback(); await s.c.execute('begin rwandahire.security_pkg.logout; end;'); } catch {} finally { try { await s.c.close(); } catch {} } }
setInterval(()=>{ for (const [id,s] of sessions) if(!s.busy && Date.now()-s.last>idle) void close(id,s); },60000).unref();
const cookie='rh_session';
function token(req) { return (req.headers.cookie||'').split(';').map(x=>x.trim()).find(x=>x.startsWith(cookie+'='))?.slice(cookie.length+1); }
const cookieHeader=(id,age)=>`${cookie}=${id}; HttpOnly; SameSite=Strict; Path=/api/live; Max-Age=${age}`;
const readRoutes={account:'my_account',profile:'my_profile',skills:'my_skills',catalog:'skill_catalog',vacancies:'my_jobs',applications:'my_applications',notifications:'my_notifications',accounts:'list_accounts',audit:'list_audit'};
const out={dir:db.BIND_OUT,type:db.STRING,maxSize:80};
function selectedSkills(v){if(v===undefined)return []; if(!Array.isArray(v)||v.length>50)bad('Select at most 50 skills.');return [...new Map(v.map(x=>{const name=text(x,250);return [name.toLowerCase(),name]})).values()];}
async function addCandidateSkills(c,items){const existing=new Set((await read(c,'my_skills')).map(r=>r.SKILL_NAME.toLowerCase()));for(const skill of items){if(!existing.has(skill.toLowerCase()))await c.execute('begin rwandahire.recruitment_pkg.add_candidate_skill(:skill); end;',{skill});}}
async function addJobSkills(c,job,items){for(const skill of items)await c.execute('begin rwandahire.recruitment_pkg.add_job_skill(:job,:skill); end;',{job,skill});}
async function mutation(c,path,b) {
 let result;
 switch(path){
 case 'apply': result=await c.execute('begin rwandahire.recruitment_pkg.apply_job(:job,:id); end;',{job:text(b.job,80),id:out}); break;
 case 'withdraw': await c.execute('begin rwandahire.recruitment_pkg.withdraw_application(:id); end;',{id:text(b.id,80)}); break;
 case 'review': await c.execute('begin rwandahire.recruitment_pkg.review_application(:id,:status); end;',{id:text(b.id,80),status:text(b.status,20)}); break;
 case 'account-status': await c.execute('begin rwandahire.recruitment_pkg.set_account_status(:id,:status); end;',{id:text(b.id,80),status:text(b.status,10)}); break;
 case 'profile': await c.execute('begin rwandahire.recruitment_pkg.save_profile(:edu,:exp,:cv); end;',{edu:text(b.edu,100,false),exp:num(b.exp),cv:{val:text(b.cv,20000,false),type:db.CLOB}}); await addCandidateSkills(c,selectedSkills(b.skills)); break;
 case 'candidate-skill': await addCandidateSkills(c,selectedSkills(b.skills??[b.skill])); break;
 case 'vacancy': result=await c.execute("begin rwandahire.recruitment_pkg.create_job(:title,:location,:lo,:hi,:edu,:exp,to_date(:closing,'FXYYYY-MM-DD'),:id); end;",{title:text(b.title),location:text(b.location,500,false),lo:num(b.lo),hi:num(b.hi),edu:text(b.edu,100,false),exp:num(b.exp),closing:date(b.closing),id:out}); await addJobSkills(c,result.outBinds.id,selectedSkills(b.skills)); break;
 case 'job-skill': await addJobSkills(c,text(b.job,80),selectedSkills(b.skills??[b.skill])); break;
 case 'publish': await c.execute('begin rwandahire.recruitment_pkg.publish_job(:job); end;',{job:text(b.job,80)}); break;
 default: bad('Unknown operation.');
 }
 await c.commit(); return {ok:true,id:result?.outBinds?.id};
}
http.createServer(async(req,res)=>{
 let s, owned, loginReserved=false;
 try {
  if(req.headers.origin && !origins.has(req.headers.origin)) return send(res,403,{error:'Origin not allowed.'});
  const url=new URL(req.url,'http://localhost'); const path=url.pathname.replace(/^\/api\/live\//,'');
  if(!url.pathname.startsWith('/api/live/')) return send(res,404,{error:'Not found.'});
  if(req.method==='GET' && path==='jobs'){ owned=await connect(); return send(res,200,{rows:await read(owned,'browse_jobs')}); }
  if(req.method==='POST' && path==='login'){
   const b=await body(req); const email=text(b.email,254); const password=text(b.password,512); // no browser-side hashes
   loginTimes=loginTimes.filter(t=>Date.now()-t<60000);
   if(loginTimes.length>=12 || pendingLogins+sessions.size>=8) return send(res,429,{error:'Too many login attempts or active sessions.'});
   loginTimes.push(Date.now()); pendingLogins++; loginReserved=true;
   owned=await connect(); await owned.execute('begin rwandahire.security_pkg.login(:email,:password); end;',{email,password:b.password});
   const account=(await read(owned,'my_account'))[0]; const id=crypto.randomBytes(32).toString('hex');
   const previous=token(req); const old=sessions.get(previous); if(old && !old.busy) await close(previous,old);
   sessions.set(id,{c:owned,last:Date.now(),busy:false}); owned=null;
   return send(res,200,{account},{'Set-Cookie':cookieHeader(id,1800)});
  }
  const id=token(req); const found=sessions.get(id);
  if(!found) return send(res,401,{error:'Please sign in.'});
  if(found.busy) return send(res,409,{error:'Another operation is running.'});
  if(Date.now()-found.last>idle){ await close(id,found); return send(res,401,{error:'Session expired.'},{'Set-Cookie':cookieHeader('',0)}); }
  s=found; s.busy=true; s.last=Date.now();
  if(req.method==='POST' && path==='logout'){ await body(req); await close(id,s); s=null; return send(res,200,{ok:true},{'Set-Cookie':cookieHeader('',0)}); }
  const headers={'Set-Cookie':cookieHeader(id,1800)};
  if(req.method==='GET' && Object.hasOwn(readRoutes,path)) return send(res,200,{rows:await read(s.c,readRoutes[path])},headers);
  if(req.method==='GET' && path==='report') return send(res,200,{rows:await read(s.c,'report_data',{kind:url.searchParams.get('kind')||''})},headers);
  if(req.method==='POST') return send(res,200,await mutation(s.c,path,await body(req)),headers);
  return send(res,404,{error:'Not found.'});
 } catch(e){ if(s) { try { await s.c.rollback(); } catch{} } const n=Number(e.errorNum); const msg=e.http?e.message:n>=20100&&n<=20599?String(e.message).split('\n')[0].replace(/^ORA-\d+:\s*/,''):'Database operation failed. Check the server terminal.'; if(!e.http && !(n>=20100&&n<=20599)) console.error(e.message); send(res,e.http||([20104,20105,20106,20107].includes(n)?401: n>=20100&&n<=20599?400:500),{error:msg}); }
 finally { if(loginReserved) pendingLogins--; if(s){s.busy=false;s.last=Date.now();} if(owned)try{await owned.close();}catch{} }
}).listen(3002,'127.0.0.1',()=>console.log('RwandaHire recruitment API: http://127.0.0.1:3002/api/live/'));
