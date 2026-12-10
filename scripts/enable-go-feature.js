// usage: node ui.js <alias> <featureApiName> [--apply]
const {chromium}=require('playwright-core'); const {execSync}=require('child_process');
const [alias,feature,flag]=process.argv.slice(2);
const url=JSON.parse(execSync(`sf org open -o ${alias} --url-only --json`,{encoding:'utf8',stdio:['ignore','pipe','ignore']})).result.url;
(async()=>{const b=await chromium.launch({executablePath:process.env.EXE,headless:true});const p=await (await b.newContext({viewport:{width:1400,height:1000}})).newPage();
p.on('request',r=>{if(r.url().includes('/aura')&&r.method()==='POST'){const m=(r.postData()||'').match(/ACTION\$([A-Za-z]+)/g);const u=r.url().match(/aura\.([A-Za-z.]+)=/);if(/Discovery/.test(r.url()))console.log('AURA',u&&u[1],(r.postData()||'').match(/"params":\{[^}]*\}/)?.[0]);}});
await p.goto(url,{waitUntil:'domcontentloaded',timeout:90000});
const o=new URL(p.url()).origin.replace('.my.salesforce.com','.my.salesforce-setup.com');
await p.goto(o+`/lightning/setup/page/feature/${feature}/home?topic=SalesforceGo`,{waitUntil:'load',timeout:90000});
await p.waitForTimeout(12000);
await p.screenshot({path:'/tmp/pw/s1.png'});
const gs=p.getByRole('button',{name:/Get Started/i}).first();
console.log('GetStarted count',await p.getByRole('button',{name:/Get Started/i}).count());
if(flag==='--apply'){await gs.click();await p.waitForTimeout(8000);await p.screenshot({path:'/tmp/pw/s2.png'});
 const sw=await p.getByRole('checkbox').all(); console.log('checkboxes',sw.length);
 await p.getByRole('button',{name:/^Turn On$/i}).first().click(); await p.waitForTimeout(4000); await p.getByRole('button',{name:/^Turn On$/i}).last().click(); await p.waitForTimeout(20000); await p.screenshot({path:'/tmp/pw/s3.png'});
 console.log('after:',(await p.evaluate(()=>document.body.innerText)).split('\n').filter(x=>/IT Service|Turn|Enabled|Done|Success|Error|Open|Manage|Get Started/i.test(x)).slice(0,20).join(' | ')); 
 console.log((await p.evaluate(()=>document.body.innerText)).split('\n').filter(x=>/IT Service|Enable|Turn|Done|Save|Next|Close/i.test(x)).slice(0,30).join(' | '));}
await b.close()})().catch(e=>console.error('ERR',e.message));
