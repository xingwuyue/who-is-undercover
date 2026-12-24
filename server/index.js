'use strict';
const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const { randomUUID }=require('node:crypto');
const { runGame, SEATS, random, drawOpening }=require('./game');
const { bindings, playerAI, clean }=require('./players');
const modes=['openai','deepseek','mixed'];
const roleKeys={平民:'civil',卧底:'spy',白板:'blank'};
function validRoleMap(map) {
  return map!==null && typeof map==='object' && !Array.isArray(map) && Object.keys(map).length===3 &&
    Object.values(roleKeys).every(k=>Object.hasOwn(map,k) &&
      (['deepseek','openai'].includes(map[k]) || (k==='civil' && map[k]==='split')));
}
function validQuestions(count) {
  return count===1 || count===2 || count==='all';
}
const idPattern=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/;
const validId=id=>typeof id==='string' && idPattern.test(id);

function problem(status,message) {
  return Object.assign(new Error(message),{status});
}
function reply(res, code, body) {
  const data=Buffer.from(JSON.stringify(body));
  res.writeHead(code,{'Content-Type':'application/json; charset=utf-8','Content-Length':data.length,
    'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Cross-Origin-Resource-Policy':'same-origin'});
  res.end(data);
}
async function jsonBody(req) {
  const chunks=[];
  let len=0;
  for await(const buf of req) {
    len+=buf.length;
    if(len>4096) throw problem(413,'请求过长');
    chunks.push(buf);
  }
  let obj;
  try { obj=JSON.parse(Buffer.concat(chunks).toString()); } catch {}
  if(!obj || typeof obj!=='object' || Array.isArray(obj)) throw problem(400,'请输入 JSON 对象');
  return obj;
}
function startOptions(b) {
  const {mode,judge='ai',seed,reversed=false,roleMap,questions='all',human=false,recover=false}=b;
  if(typeof recover!=='boolean')throw problem(400,'重试开关应为布尔值');
  if(typeof human!=='boolean')throw problem(400,'真人入局应为布尔值');
  if(!modes.includes(mode) || judge!=='ai')
    throw problem(400,'只支持实时对局和 DeepSeek 每局重新出题');
  if(seed!=null && (!Number.isInteger(seed) || seed<0 || seed>4294967295))
    throw problem(400,'随机种子需为 0 到 4294967295 的整数');
  if(typeof reversed!=='boolean' || (reversed && mode!=='mixed'))
    throw problem(400,'只有双模型局可换席，reversed 应为布尔值');
  if(roleMap!==undefined && (mode!=='mixed' || 'reversed' in b || !validRoleMap(roleMap)))
    throw problem(400,'按身份分配需在双模型局分别设置平民、卧底和白板，不可同时指定奇偶席');
  if(!validQuestions(questions))
    throw problem(400,'首轮提问人数应为 1、2 或 all');
  // Providers can be chosen by role. Only the server assigns roles to seats.
  if(Object.keys(b).some(k=>!['mode','judge','seed','reversed','roleMap','questions','human','recover'].includes(k)))
    throw problem(400,'开局参数包含未知字段');
  return {mode,judge,seed:seed??undefined,reversed,roleMap,questions,human,recover};
}
function header(job) {
  const {id,mode,models,judge,createdAt,reversed=false,questions=1}=job;
  const last=job.events.at(-1);
  const byRole=Boolean(job.roleMap);
  return {id,mode,models:byRole?SEATS.map(()=>'隐藏'):models,byRole,questions,judge,
    createdAt,reversed,rounds:last?.type==='end'?last.round:0};
}
function archived(g,id) {
  // Keep history a strict allowlist, including for files copied from old builds.
  if(!Array.isArray(g?.events))return false;
  const last=g.events.at(-1);
  return g.done===true && !g.error && g.id===id && modes.includes(g.mode) && g.judge==='ai'
    && last?.type==='end' && [1,2,3,4].includes(last.round)
    && Array.isArray(g.models) && g.models.length===6 && g.models.every(m=>typeof m==='string'
        && /^[\w./:-]{1,120}$/.test(m))
    && typeof g.createdAt==='string' && Number.isFinite(Date.parse(g.createdAt))
    && new Date(g.createdAt).toISOString()===g.createdAt
    && (g.reversed===undefined || typeof g.reversed==='boolean')
    && (g.questions===undefined || validQuestions(g.questions))
    && (g.roleMap===undefined ? last.models===undefined :
      g.mode==='mixed' && !g.reversed && validRoleMap(g.roleMap)
      && Array.isArray(last.models) && last.models.length===6 && g.models.every((m,i)=>m===last.models[i]))
    && g.rematchOf===undefined;
}
function restore(folder,id) {
  if(!validId(id)) return;
  try {
    const g=JSON.parse(fs.readFileSync(path.join(folder,id+'.json'),'utf8'));
    if(archived(g,id))return g;
  } catch {}
}
function providersFor(mode,reversed,roleMap,roles,pick) {
  if(roleMap){
    const pool=['deepseek','deepseek','openai','openai'];
    return roles.map(r=>r==='平民' && roleMap.civil==='split'
      ?pool.splice(pick(pool.length),1)[0]:roleMap[roleKeys[r]]);
  }
  if(mode!=='mixed')return SEATS.map(()=>mode);
  const openAIParity=reversed?0:1;
  return SEATS.map(seat=>seat%2===openAIParity?'openai':'deepseek');
}
// Keep the private capability and unanswered turn outside the saved match.
function joinTable(live,signal) {
  const ai=live.act;
  const player={key:randomUUID(),pending:null};
  live.act=(task,v,x)=>{
    if(v.seat!==1)return ai(task,v,x);
    signal.throwIfAborted();
    return new Promise((resolve,reject)=>{
      const abort=()=>{player.pending=null;reject(signal.reason);};
      signal.addEventListener('abort',abort,{once:true});
      player.pending={turn:randomUUID(),task,round:v.round,...x};
      player.submit=body=>{
        if(body.turn!==player.pending?.turn || !player.pending)throw problem(409,'这次操作已结束');
        const action=clean(task,body,v,x);
        if(!action){
          if(x.candidates&&!x.candidates.includes(body.target))throw problem(400,'请选择一个有效座位');
          if(task==='guess')throw problem(400,'请输入 2 至 6 个汉字，不加标点');
          if(task==='ask'&&/\d+\s*号/.test(body.text))throw problem(400,'系统会自动加上座号，请只写问题');
          throw problem(400,'请说 1 至 28 字，避开原词、括号标记和纯符号');
        }
        signal.removeEventListener('abort',abort);
        player.pending=null;
        player.submit=null;
        resolve(action);
      };
    });
  };
  return player;
}
// Suspend only failed seats. Votes already committed stay in the same ballot.
function allowRetries(live,signal) {
  const pending=new Map(),act=live.act;
  live.act=async(task,v,x)=>{
    for(;;){
      signal.throwIfAborted();
      try{return await act(task,v,x);}
      catch(e){
        signal.throwIfAborted();
        if(!e.retryReason)throw e;
        const id=randomUUID();
        const info={id,seat:v.seat,round:v.round,task,reason:e.retryReason};
        console.warn('WAIT_RETRY',v.round,v.seat,task,e.retryReason);
        await new Promise((resolve,reject)=>{
          const cancel=()=>{pending.delete(id);reject(signal.reason);};
          signal.addEventListener('abort',cancel,{once:true});
          pending.set(id,{info,resume(){
            signal.removeEventListener('abort',cancel);
            pending.delete(id);
            resolve();
          }});
        });
      }
    }
  };
  return pending;
}
function latestId(folder) {
  try {return fs.readFileSync(path.join(folder,'last.txt'),'utf8').trim();} catch {}
}
function persist(folder, job) {
  const file=path.join(folder,job.id+'.json');
  const ref=path.join(folder,'last.txt');
  const {signal, ...record}=job;
  fs.mkdirSync(folder,{recursive:true});
  fs.writeFileSync(file+'.tmp',JSON.stringify({...record,done:true}),'utf8');
  fs.renameSync(file+'.tmp',file);
  fs.writeFileSync(ref+'.'+job.id+'.tmp',job.id,'utf8');
  fs.renameSync(ref+'.'+job.id+'.tmp',ref);
}
function createHost({env=process.env, transport=fetch,
  folder=path.resolve(env.WD_DATA_DIR||path.join(__dirname,'runs'))}={}) {
  const configured=bindings(env);
  const recent=new Map();
  // Keep only public summaries and sanitized words. Never cache archived transcripts.
  const summaries=new Map();
  const usedWords=new Set();
  const wordFile=path.join(folder,'dealt-words.txt');
  let historyLoaded=false,historyPending=null;
  let active=null;
  function byId(id) {
    if(!validId(id))throw problem(404,'未找到对局');
    const job=recent.get(id) || restore(folder,id);
    if(!job) throw problem(404,'未找到对局');
    return job;
  }
  // Share the first scan across history, replay and start requests. Opening a match
  // must wait until the judge can exclude all words, not just the last 20 results.
  function history() {
    return historyPending??=readHistory().finally(()=>{historyPending=null;});
  }
  async function readHistory() {
    let entries;
    try { entries=await fs.promises.readdir(folder,{withFileTypes:true}); }
    catch(e) {
      if(e.code!=='ENOENT')throw problem(500,'无法读取存档目录');
      entries=[];
    }
    const ids=entries.filter(e=>e.isFile() && e.name.endsWith('.json'))
      .map(e=>e.name.slice(0,-5)).filter(validId);
    // Read in bounded batches on first use, without blocking active polling.
    const missing=ids.filter(id=>!summaries.has(id));
    const pairs=new Map();
    for(let i=0;i<missing.length;i+=12) {
      await Promise.all(missing.slice(i,i+12).map(async id=>{
        try {
          const data=await fs.promises.readFile(path.join(folder,id+'.json'),'utf8');
          const g=JSON.parse(data);
          if(!archived(g,id))return;
          summaries.set(id,header(g));
          const {roles,words}=g.events.at(-1);
          if(!Array.isArray(roles) || !Array.isArray(words))return;
          const pair=clean('pair',{major:words[roles.indexOf('平民')],minor:words[roles.indexOf('卧底')]});
          if(pair)pairs.set(id,pair);
        } catch { /* Ignore invalid or concurrently removed records. */ }
      }));
    }
    const last=latestId(folder);
    const games=ids.map(id=>summaries.get(id)).filter(Boolean)
      .sort((a,b)=>b.createdAt.localeCompare(a.createdAt) || Number(b.id===last)-Number(a.id===last)
        || b.id.localeCompare(a.id));
    // Insert oldest first. The judge prompt only includes the most recent terms,
    // while validation still checks every word ever read from a valid match.
    for(let i=games.length-1;i>=0;i--) {
      for(const word of pairs.get(games[i].id)??[]) {
        usedWords.delete(word);
        usedWords.add(word);
      }
    }
    if(!historyLoaded){
      try{
        for(const word of fs.readFileSync(wordFile,'utf8').split(/\s+/)){
          if(!/^[\p{Script=Han}]{2,6}$/u.test(word))continue;
          usedWords.delete(word);
          usedWords.add(word);
        }
      }catch(e){if(e.code!=='ENOENT')throw problem(500,'无法读取出题记录');}
    }
    historyLoaded=true;
    return games.slice(0,20);
  }
  function cancel() {
    if(!active)return;
    active.job.error='本局已停止';
    active.job.done=true;
    active.abort.abort();
    active=null;
  }
  async function start(opts) {
    if(active)throw problem(409,'请先停止当前对局');
    const {mode,judge,roleMap,reversed,questions}=opts;
    if(!configured.deepseek)throw problem(422,'每局需要 DeepSeek 出题，请先配置 DeepSeek 密钥');
    const pick=random(opts.seed);
    const opening=drawOpening(pick);
    const providers=providersFor(mode,reversed,roleMap,opening.roles,pick);
    if(providers.some(p=>!configured[p]))throw problem(422,'所选模型未配置密钥');
    if(!historyLoaded) {
      await history();
      if(active)throw problem(409,'请先停止当前对局');
    }
    const abort=new AbortController();
    if(opts.human)providers[0]='human';
    const job={id:randomUUID(),mode,judge,judgeProvider:'deepseek',providers,reversed,roleMap,questions,
      counts:Object.keys(roleKeys).map(role=>opening.roles.filter(r=>r===role).length),
      efforts:providers.map(p=>configured[p]?.effort||''),
      models:providers.map(p=>p==='human'?'human':configured[p].model),
      createdAt:new Date().toISOString(),events:[],words:[],audit:[],done:false,error:'',signal:abort.signal};
    const live=playerAI({configured,providers,usedWords,transport,signal:abort.signal,audit:job.audit,
      blindEstimate:env.WD_BLIND_ESTIMATE==='1'});
    const drawPair=live.pair;
    live.pair=async()=>{
      const pair=await drawPair();
      abort.signal.throwIfAborted();
      // Reserve before dealing, even if the match never reaches its final reveal.
      fs.mkdirSync(folder,{recursive:true});
      fs.appendFileSync(wordFile,pair.slice().sort().join('\n')+'\n','utf8');
      return pair;
    };
    const retries=opts.recover?allowRetries(live,abort.signal):null;
    const player=opts.human?joinTable(live,abort.signal):null;
    active={job,abort,player,retries};
    recent.set(job.id,job);
    if(recent.size>32)recent.delete(recent.keys().next().value);
    (async()=>{
      try{
        await runGame(job,{...opts,opening,pick},live);
        abort.signal.throwIfAborted();
        job.endedAt=new Date().toISOString();
        try { persist(folder,job); summaries.set(job.id,header(job)); }
        catch { job.error='对局已结束，存档写入失败'; }
      } catch(err) {
        if(!abort.signal.aborted) {
          job.error=err?.userMessage||'对局异常，已停止';
          abort.abort();
        }
      } finally {
        job.done=true;
        if(active?.job===job) active=null;
      }
    })();
    return player?{...header(job),playerKey:player.key}:header(job);
  }
  const server=http.createServer(async(req,res)=>{
    try{
      // No remote clients, browser origins, CORS, command execution or arbitrary endpoints.
      if(req.headers.origin || req.headers['sec-fetch-site']==='cross-site' ||
         !/^(?:127\.0\.0\.1|localhost)(?::\d{1,5})?$/.test(req.headers.host||''))throw problem(403,'仅限本机控制台');
      const url=new URL(req.url,'http://127.0.0.1');
      const param=k=>{
        if(url.searchParams.getAll(k).length>1)throw problem(400,'查询参数重复');
        return url.searchParams.get(k);
      };
      const ok=x=>reply(res,200,x);
      switch(req.method+' '+url.pathname) {
        case 'GET /health':return ok({ok:true,app:'mask6',freshJudge:'deepseek',providers:Object.keys(configured)});
        case 'GET /history':return ok({games:await history()});
        case 'POST /start':return ok(await start(startOptions(await jsonBody(req))));
        case 'POST /stop':{
          const {id}=await jsonBody(req);
          if(!validId(id))throw problem(400,'停止对局需要有效的对局编号');
          if(active?.job.id===id)cancel();
          else byId(id);
          return ok({ok:true,id});
        }
        case 'GET /last':{
          // The old last.txt may refer to a retired scripted match.
          const [latest]=await history();
          if(!latest)throw problem(404,'还没有完整的 AI 对局');
          return ok(latest);
        }
        case 'GET /poll':{
          const job=byId(param('id'));
          const raw=param('from')??'0';
          const from=Number(raw);
          if(!/^\d+$/.test(raw)||!Number.isInteger(from)||from>job.events.length)throw problem(400,'事件位置无效');
          const player=active?.job===job?active.player:null;
          const data={events:job.events.slice(from),done:job.done,error:job.error};
          if(job.counts)data.counts=job.counts;
          if(active?.job===job && active.retries?.size)
            data.retry=active.retries.values().next().value.info;
          if(player && req.headers['x-player']===player.key)
            data.private={word:job.words[0]||'',pending:player.pending};
          return ok(data);
        }
        case 'POST /retry':{
          const body=await jsonBody(req);
          const retry=active?.job.id===body.id && active?.retries?.get(body.retry);
          if(!retry)throw problem(409,'该操作已结束');
          retry.resume();
          return ok({ok:true});
        }
        case 'POST /action':{
          const body=await jsonBody(req);
          if(!active?.player || active.job.id!==body.id || req.headers['x-player']!==active.player.key)
            throw problem(403,'本局未授权');
          if(!active.player.pending)throw problem(409,'本次操作已结束');
          active.player.submit(body);
          return ok({ok:true});
        }
        case 'GET /card':{
          const job=byId(param('id'));
          const raw=param('seat');
          if(!/^[1-6]$/.test(raw))throw problem(400,'座位应为 1 到 6');
          const seat=Number(raw);
          if(job.providers?.[0]==='human'&&!job.done)throw problem(403,'真人局不能看牌');
          if(!job.words.length)throw problem(409,job.error||'正在出题');
          return ok({word:job.words[seat-1]});
        }
        default:throw problem(404,'未找到接口');
      }
    }catch(e){reply(res,e.status||500,{error:e.status?e.message:'服务异常'});}
  });
  server.cancel=cancel;
  return server;
}
if(require.main===module){
  const file=path.resolve(__dirname,'../.env');
  if(process.env.WD_SHOW_MANAGED!=='1' && fs.existsSync(file))process.loadEnvFile(file);
  const port=Number(process.env.WD_PORT||3917);
  const app=createHost();
  app.on('error',e=>{console.error('mask6 无法启动',e.code);process.exitCode=1;});
  app.listen(port,'127.0.0.1',()=>console.log('mask6 http://127.0.0.1:'+port));
  const halt=()=>{app.cancel(); app.close(); app.closeAllConnections();};
  process.once('SIGINT',halt);process.once('SIGTERM',halt);
}
module.exports={createHost,startOptions};
