import {extractText,parseCv,MAX_CV_BYTES} from './lib/cvParse'
export function inferCv(text:string,catalog:string[]){
 const fields=parseCv(text)
 const education=fields.education||''
 const degree=/\b(ph\.?\s*d\.?|doctorate|doctoral)\b/i.test(education)?'PHD':/\b(master(?:'s|s)?|m\.?\s*sc\.?|mba|m\.?\s*a\.?)\b/i.test(education)?'MASTER':/\b(bachelor(?:'s|s)?|b\.?\s*sc\.?|b\.?\s*a\.?|beng)\b/i.test(education)?'BACHELOR':/\bdiploma\b/i.test(education)?'DIPLOMA':/\b(secondary|high school)\b/i.test(education)?'SECONDARY':''
 const years=[...text.matchAll(/\b(\d{1,2}(?:\.\d+)?)\s*\+?\s*(?:years?|yrs?)(?:\s+of)?\s+(?:professional\s+|work\s+|relevant\s+)?experience\b/gi)].map(m=>Number(m[1])).filter(n=>n<=60)
 const uniqueYears=[...new Set(years)]
 const norm=(x:string)=>x.trim().toLowerCase().replace(/\s+/g,' ')
 const extracted=new Set((fields.skills||'').split(/[,;|\n]/).map(norm).filter(Boolean))
 const skills=catalog.filter(s=>extracted.has(norm(s))).slice(0,50)
 const unmatched=[...extracted].filter(s=>!catalog.some(c=>norm(c)===s))
 return {degree,years:uniqueYears.length===1?String(uniqueYears[0]):'',skills,unmatched,fields}
}
export async function readCv(file:File,catalog:string[]){
 if(!file.name.toLowerCase().endsWith('.pdf'))throw new Error('Choose a PDF CV.')
 if(!file.size||file.size>MAX_CV_BYTES)throw new Error('Choose a non-empty PDF up to 10 MB.')
 const {text,format}=await extractText(file)
 if(format!=='PDF'||text.replace(/\s/g,'').length<40)throw new Error('No readable PDF text found. Use a text-based PDF rather than a scan.')
 return {...inferCv(text,catalog),text:text.slice(0,20000),truncated:text.length>20000}
}
