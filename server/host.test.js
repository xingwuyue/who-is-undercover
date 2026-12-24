'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const path=require('node:path');
const fs=require('node:fs');
const {randomUUID}=require('node:crypto');
const {createHost}=require('./index');
const {runGame,random,SEATS,NAMES,checkVotes}=require('./game');
const {instruction,clean,playerAI,bindings}=require('./players');
const {setTimeout:delay}=require('node:timers/promises');

function fakeKeys() {return {DEEPSEEK_API_KEY:'fake-a',OPENAI_API_KEY:'fake-b',OPENAI_MODEL:'test-gpt',DEEPSEEK_MODEL:'test-ds'};}
function workspace(t) {
  const dir=fs.mkdtempSync(path.join(__dirname,'.qa-'));
  t.after(()=>{
    for(const name of fs.readdirSync(dir)){
      if(['last.txt','dealt-words.txt'].includes(name) || /^[a-f0-9-]{36}\.json$/.test(name))fs.unlinkSync(path.join(dir,name));
    }
    fs.rmdirSync(dir);
  });
  return dir;
}
async function openServer(t,opts={}){
  const s=createHost({env:{},folder:opts.folder??workspace(t),transport:()=>assert.fail('不应联网'),...opts});
  await new Promise(resolve=>s.listen(0,'127.0.0.1',resolve));
  t.after(()=>{s.cancel();s.close();s.closeAllConnections();});
  return async (route,b,status=200,headers={})=>{
    const res=await fetch('http://127.0.0.1:'+s.address().port+route,{
      method:b===undefined?'GET':'POST',body:b===undefined?undefined:JSON.stringify(b),headers});
    const data=await res.json();
    assert.equal(res.status,status,route+' '+JSON.stringify(data));
    return data;
  };
}

async function finished(call,id){
  for(let n=0;n<100;n++){
    const p=await call('/poll?id='+id);
    if(p.done)return p;
    await delay(10);
  }
  assert.fail('模拟服务未能及时结束本局');
}

function mock(tag='我觉得有点像。',makePair=()=>({major:'橙汁',minor:'汽水'})){
  const judges=[],rows=[],deck=[];
  let pair;
  const transport=async(url,opts)=>{
    const {messages,model}=JSON.parse(opts.body);
    const seat=Number(messages[0].content.match(/你是(\d)号/)?.[1]);
    let content;
    if(!seat){
      judges.push({model,messages,url});
      deck.length=0;
      pair=makePair(judges.length);
      content=pair;
    }else{
      const v=JSON.parse(messages[1].content);
      rows.push({seat,v,model,messages,url});
      deck[seat-1]=v.自己的牌;
      if(v.行动.startsWith('从候选'))content={target:v.候选座位[0],text:'你认真的吗？'};
      else if(v.行动.startsWith('从合法')){
        const target=deck.indexOf(v.轮次===1?pair.minor:'白板')+1;
        content={target:v.候选座位.includes(target)?target:v.候选座位[0]};
      }else if(v.行动.startsWith('你是刚出局'))content={text:pair.major};
      else content={text:tag};
    }
    return Response.json({model,choices:[{message:{content:JSON.stringify(content)}}]});
  };
  return {rows,deck,judges,transport};
}

test('首轮提示结合已公开描述留出猜法，问答不套特征，后续逐步加深，猜词仍可直接作答',()=>{
  const view={seat:1,word:'白板',alive:SEATS,round:1,history:[{type:'round',round:1}]};
  const action=(task,change={})=>JSON.parse(instruction(task,{...view,...change})[1].content).行动;
  const history=[...view.history,{type:'say',round:1,seat:2,text:'一换地方我就不习惯。'}];
  assert.match(action('say'),/至少三种合理答案/);
  assert.match(action('say',{history,word:'西瓜'}),/前面几句话/);
  assert.match(action('ask'),/别追问外形/);
  assert.match(action('reply'),/不要为自证/);
  assert.match(action('say',{round:2,history}),/第二轮/);
  assert.match(action('say',{round:3,history}),/更具体/);
  assert.match(action('guess',{history}),/完整原词/);
  assert.doesNotMatch(instruction('guess',view)[0].content,/太明显就换个角度/);
});

test('持词者在白板出局前保留歧义，白板出局后才收紧线索，猜词不受干扰',()=>{
  const v={seat:3,word:'窗帘',alive:SEATS,round:2,history:[{type:'out',seat:1,role:'平民'}]};
  const prompt=(task,view)=>instruction(task,view).map(m=>m.content).join(' ');
  for(const task of ['say','ask','reply','defend']){
    assert.match(prompt(task,v),/主动误导/);
    assert.doesNotMatch(prompt(task,{...v,word:'白板'}),/主动误导/);
  }
  assert.match(prompt('reply',v),/不讲原理/);
  assert.doesNotMatch(prompt('guess',{...v,word:'白板'}),/主动误导|窗帘/);
  const after={...v,history:[{type:'out',seat:1,role:'白板'},{type:'guess',correct:false}]};
  assert.match(prompt('say',after),/停止误导/);
  assert.doesNotMatch(prompt('say',after),/主动误导|留两种解释/);
});

test('持词者只按公开记录判断少数派，票型及质疑触发自保，白板不获得身份线索',()=>{
  const v={seat:3,word:'窗帘',alive:SEATS,round:1,history:[]};
  const system=(task,view)=>instruction(task,view)[0].content;
  assert.match(system('say',v),/主动误导/);
  const history=[{type:'say',round:1,seat:3,text:'每次换它我都头疼。'},
    {type:'out',round:1,seat:6,role:'白板'},{type:'guess',round:1,seat:6,text:'百叶窗',correct:false}];
  const prompt=system('say',{...v,history});
  assert.match(prompt,/少数派/);
  assert.doesNotMatch(prompt,/被怀疑时|推断自己是卧底/);
  assert.match(system('say',{...v,word:'百叶窗',history}),/推断自己是卧底/);
  assert.doesNotMatch(system('say',{...v,word:'百叶窗',history:history.slice(0,2)}),/推断自己是卧底/);
  assert.doesNotMatch(system('say',{...v,history:history.slice(0,1)}),/少数派/);
  for(const cue of [{type:'ask',target:3,seat:5},{type:'vote',votes:[{seat:1,target:3}]}]){
    const view={...v,history:[...history,cue]};
    assert.match(system('reply',view),/被怀疑时/);
    assert.match(system('vote',view),/优先自保/);
    assert.doesNotMatch(system('say',{...view,word:'白板'}),/少数派|被怀疑时/);
    assert.equal(system('reply',{...view,role:'卧底'}),system('reply',{...view,role:'平民'}));
  }
  assert.doesNotMatch(system('say',{...v,history:[...history,{type:'out',role:'卧底'}]}),/少数派/);
});

test('白板猜错后，各席只用其他在场者发言推测，自保时仍禁止说原词和推测词',async()=>{
  const history=[{type:'say',seat:1,text:'本人的话'},{type:'say',seat:2,text:'别人的话'},
    {type:'say',seat:6,text:'出局者的话'},{type:'out',seat:6,role:'白板'},{type:'guess',seat:6,text:'布袋',correct:false}];
  const v={name:'招财猫',seat:1,word:'纸盒',round:2,alive:[1,2,3,4,5],history};
  const inputs=[],audit=[];
  const ai=playerAI({configured:bindings(fakeKeys()),providers:['deepseek'],signal:new AbortController().signal,audit,blindEstimate:true,
    transport:async(url,opts)=>{
      inputs.push(JSON.parse(JSON.parse(opts.body).messages[1].content));
      return Response.json({choices:[{message:{content:JSON.stringify({text:inputs.length===1?'纸袋':'我总舍不得扔。'})}}]});
    }});
  await ai.act('say',v);
  assert.deepEqual(inputs[0],{其他在场者的发言:[history[1]],白板猜错的词:'布袋'});
  assert.equal(inputs[1].自己推测的多数词,'纸袋');
  assert(!Object.hasOwn(inputs[1],'自己的牌'));
  assert.equal(clean('say',{text:'纸袋。'},v,{estimate:'纸袋'}),undefined);
  assert.equal(clean('say',{text:'纸盒。'},v,{estimate:'纸袋'}),undefined);
  assert.equal(clean('estimate',{text:'布袋'},v),undefined);
  assert.deepEqual(audit.map(a=>a.task),['estimate','say']);
});

test('随机模拟 1000 局，逐局出题，覆盖所有座位、胜方、质疑人数和投票规则',async()=>{
  const spySeats=new Set(),wins=new Set();
  let ties=0,calls=0;
  for(let seed=0;seed<1000;seed++){
    const pick=random(seed+1);
    const questions=[1,2,'all'][seed%3];
    const action={
      pair:async()=>{calls++;return ['夜宵','晚餐'];},
      act:async(task,v,x)=>{
        if(task==='vote')return {target:x.candidates[pick(x.candidates.length)]};
        if(task==='ask')return {target:x.candidates[pick(x.candidates.length)],text:'你再想想？'};
        if(task==='guess')return {text:pick(2)?'夜宵':'早餐'};
        return {text:'我还没想好。'};
      }
    };
    const a={events:[]};
    await runGame(a,{mode:'mixed',seed,questions},action);
    checkExchanges(a.events,questions);
    assert.deepEqual(a.events[0],{type:'deal',round:1});
    const alive=SEATS.slice();
    let ask=null;
    const last=a.events.at(-1);
    assert.equal(last.type,'end');
    assert.notEqual(last.roles[a.events.find(e=>e.type==='say').seat-1],'白板');
    assert.equal(a.words.filter(w=>w==='夜宵').length,4);
    assert.equal(a.words.filter(w=>w==='晚餐').length,1);
    assert.equal(a.words.filter(w=>w==='白板').length,1);
    spySeats.add(last.roles.indexOf('卧底')+1);
    wins.add(last.winner);
    for(const e of a.events) {
      if(e.type!=='end') {
        assert.equal(e.roles,undefined);
        assert.equal(e.words,undefined);
      }
      if(e.type==='out') {
        assert.ok(alive.includes(e.seat));
        alive.splice(alive.indexOf(e.seat),1);
      }
      if(e.type==='vote') {
        assert.equal(e.votes.length,alive.length);
        if(e.tied.length)ties++;
        checkVotes(e.votes,alive,alive);
      }
      if(['say','ask','reply'].includes(e.type)) {
        assert.ok(alive.includes(e.seat));
        assert.ok([...e.text].length<=32);
        for(const w of a.words)assert.equal(e.text.includes(w),false,w+' / '+e.text);
      }
      if(e.type==='ask'){ask=e;assert.ok(alive.includes(e.target));}
      if(e.type==='reply'){assert.equal(ask.target,e.seat);assert.equal(ask.seat,e.target);ask=null;}
      if(e.type==='guess')assert.equal(last.roles[e.seat-1],'白板');
    }
    assert.ok(last.round<=3);
    const survivors=alive.map(seat=>last.roles[seat-1]);
    if(last.winner==='卧底') {
      assert.deepEqual(survivors.sort(),['平民','平民','卧底'].sort());
      assert.equal(last.round,3);
      assert.equal(a.events.find(e=>e.type==='guess').correct,false);
    }
    if(last.winner==='白板' && !a.events.some(e=>e.type==='guess'&&e.correct)){
      assert.equal(last.round,3);
      assert.deepEqual(survivors.sort(),['平民','平民','白板'].sort());
    }
    if(last.winner==='潜伏者')assert.deepEqual(survivors.sort(),['平民','卧底','白板'].sort());
    if(last.winner==='平民')assert.ok(survivors.every(r=>r==='平民'));
  }

  assert.equal(calls,1000);
  assert.equal(spySeats.size,6);
  assert.ok(ties>0);
  assert.deepEqual(wins,new Set(['平民','白板','卧底','潜伏者']));
});
test('拒绝数字字符串、自投、候选外、重复、缺票；原词、夹杂标记及越长台词不直接上屏',()=>{
  const v={seat:1,word:'烤鸭'},x={candidates:[2,4,5]};
  for(const target of [1,'4','4号',3,6,true,2.1,null,undefined])assert.equal(clean('vote',{target},v,x),undefined);
  assert.deepEqual(clean('vote',{target:4},v,x),{target:4});
  for(const text of ['  ','烤鸭真好','烤  鸭','烤，鸭','<tag>','太长了'.repeat(10)])assert.equal(clean('say',{text},v,{}),undefined);
  for (const choices of [[1,2,3],[3,1],[2,3,4]])assert.throws(()=>checkVotes(choices.map((target,i)=>({seat:i+1,target})),[1,2,3],[1,2,3]));
  assert.throws(()=>checkVotes([{seat:1,target:2},{seat:1,target:2}],[1,2],[1,2]));
  for(const [major,minor] of [['卧底','白板'],['西瓜','西瓜汁'],['香蕉','香蕉'],['棒球','球'],['[]','金鱼']])assert.equal(clean('pair',{major,minor}),undefined);
});
test('三轮上限、平票答辩后二次平票公开抽签；票未结算前信息相同，双方蒙混至最后一名平民',async()=>{
  const s={events:[]};
  const views=[],votes=new Map();
  const fake={pair:async()=>['夜宵','晚餐'],act:async(task,v,x)=>{
    views.push({task,v,x});
    if(task==='vote') {
      const k=v.round+'-'+v.history.length;
      if(!votes.has(k))votes.set(k,[]);
      votes.get(k).push(JSON.stringify(v.history));
      const civil=v.alive.filter(i=>s.words[i-1]==='夜宵');
      const [a,b]=civil;
      if(v.round===1){
        const rest=v.alive.filter(i=>i!==a&&i!==b);
        if(v.seat===a)return {target:b};
        if(v.seat===b)return {target:a};
        return {target:rest.indexOf(v.seat)<2?a:b};
      }
      return {target:v.seat===a?b:a};
    }
    if(task==='ask')return {target:x.candidates[0],text:'你确定吗？'};
    return {text:'这可不好说。'};
  }};
  await runGame(s,{mode:'mixed',judge:'ai',seed:703},fake);
  checkExchanges(s.events,'all');
  assert.equal(s.events.at(-1).winner,'潜伏者');
  const dv=s.events.filter(e=>e.type==='vote'&&e.draw);
  assert.equal(dv.length,1);
  assert.equal(s.events.find(e=>e.type==='out').seat,dv[0].draw);
  for(const rows of votes.values())assert.equal(new Set(rows).size,1);
  for(const {task,v,x} of views){
    assert.deepEqual(Object.keys(v).sort(),['seat','name','word','alive','round','history'].sort());
    assert.equal(v.word,s.words[v.seat-1]);
    const rendered=JSON.stringify(instruction(task,v,x));
    for(const w of ['夜宵','晚餐'])if(w!==v.word)assert.equal(rendered.includes(w),false);
    assert.equal(v.history.some(e=>e.type==='end'),false);
  }
});
test('玩家视野不能改变裁判历史，白板仅一次猜词，错误淘汰后仍继续至平民胜',async()=>{
  const s={events:[]};
  let attempts=0;
  const fake={pair:async()=>['西瓜','冬瓜'],act:async(task,v,x)=>{
    v.history[0].type='改写';
    if(task==='guess'){attempts++;return {text:'南瓜'};}
    if(task==='vote'){
      const evil=s.words.indexOf(v.round===1?'白板':'冬瓜')+1;
      return {target:v.seat!==evil?evil:x.candidates[0]};
    }
    if(task==='ask')return {target:x.candidates[0],text:'你确定吗？'};
    return {text:'再看吧。'};
  }};
  await runGame(s,{mode:'deepseek',judge:'ai',seed:550},fake);
  assert.equal(attempts,1);
  assert.equal(s.events.at(-1).winner,'平民');
  assert.equal(s.events[0].type,'deal');
});
test('模拟双模型联机，只给裁判出词权，每位玩家收到独立提示与合法投票候选，不发送模型密钥',async t=>{
  const seen=new Set(),requests=[],deck=[];
  const transport=async(url,opts)=>{
    const body=JSON.parse(opts.body);
    assert.equal(JSON.stringify(body).includes('fake-'),false);
    assert.equal(body.messages.length,2);
    const sys=body.messages[0].content;
    let content;
    if(sys.includes('只输出 JSON 对象')){
      assert.equal(requests.length,0);
      assert.equal(body.model,'test-ds');
      assert.equal(sys.includes('号招财猫'),false);
      content={major:'红茶',minor:'咖啡'};
    } else {
      const seat=+sys.match(/你是(\d)号/)[1];
      const v=JSON.parse(body.messages[1].content);
      assert.equal(body.model,seat%2?'test-gpt':'test-ds');
      assert.equal(url.includes('openai.com'),seat%2===1);
      seen.add(seat);
      deck[seat-1]=v.自己的牌;
      assert.equal(sys.includes(NAMES[seat-1]),true);
      for(const w of ['红茶','咖啡'])if(v.自己的牌!==w)assert.equal(JSON.stringify(body).includes(w),false);
      if(v.行动.startsWith('从候选')) content={target:v.候选座位[0],text:'你真这么想？'};
      else if(v.行动.startsWith('从合法')) {
        const special=deck.indexOf(v.轮次===1?'咖啡':'白板')+1;
        content={target:v.候选座位.includes(special)?special:v.候选座位[0]};
      } else if(v.行动.startsWith('你是刚出局'))content={text:'红茶'};
      else content={text:'我比较喜欢热的。'};
    }
    requests.push(body.model);
    return Response.json({id:'req-id',model:body.model,choices:[{message:{content:JSON.stringify(content)}}]});
  };
  const folder=workspace(t);
  const call=await openServer(t,{env:fakeKeys(),transport,folder});
  assert.deepEqual((await call('/health')).providers,['deepseek','openai']);
  const {id,models,questions}=await call('/start',{mode:'mixed',judge:'ai',seed:42});
  assert.equal(questions,'all');
  assert.deepEqual(models,['test-gpt','test-ds','test-gpt','test-ds','test-gpt','test-ds']);
  const p=await finished(call,id);
  assert.equal(p.error,'');assert.equal(p.done,true);
  assert.equal(p.events.at(-1).winner,'白板');
  assert.equal(p.events.at(-1).round,2);
  checkExchanges(p.events,'all');
  assert.equal(seen.size,6);
  const raw=fs.readFileSync(path.join(folder,id+'.json'),'utf8');
  assert.equal(raw.includes('fake-'),false);
  const rows=JSON.parse(raw).audit;
  assert.equal(rows.filter(r=>r.task==='pair').length,1);
  for(const task of ['ask','reply']){
    const calls=rows.filter(r=>r.task===task);
    assert.equal(calls.length,6);
    assert.ok(calls.every(r=>r.round===1));
  }
  assert.equal(rows.length,requests.length);
  assert.ok(rows.every(r=>r.ok&&r.returned===r.requested&&r.requestId==='req-id'));
});
test('未配置 DeepSeek 时不向其他模型请求出题，拒绝所有本地或复用题目的开局',async t=>{
  const ai=mock();
  const call=await openServer(t,{env:{...fakeKeys(),DEEPSEEK_API_KEY:''},transport:ai.transport});
  const health=await call('/health');
  assert.deepEqual(health.providers,['openai']);
  assert.equal(health.freshJudge,'deepseek');
  for(const mode of ['deepseek','mixed','openai']){
    const result=await call('/start',{mode},422);
    assert.match(result.error,/DeepSeek/);
  }
  const live=await openServer(t,{env:fakeKeys(),transport:ai.transport});
  for(const invalid of [{},{mode:'demo'},{mode:'demo',judge:'ai'},{mode:'openai',judge:'local'},
      {mode:'mixed',rematchOf:randomUUID()},{mode:'mixed',judge:'local',rematchOf:randomUUID()},
      {mode:'mixed',opening:{pair:['青椒','辣椒']}},{mode:'deepseek',roles:[]},
      {mode:'openai',reversed:true},{mode:'mixed',reversed:'false'},{mode:'mixed',seed:-1}]){
    await live('/start',invalid,400);
  }
  assert.equal(ai.judges.length,0);
  assert.equal(ai.rows.length,0);
  assert.deepEqual(await live('/history'),{games:[]});
});

test('新局只向 DeepSeek 请求新词，同种子、换席和服务重启均不沿用旧词，选手不见去重提示',async t=>{
  const env=fakeKeys(),folder=workspace(t);
  const pairs=[
    {major:'橙汁',minor:'汽水'},
    {major:'汽水',minor:'橙汁'},
    {major:'奶茶',minor:'橙汁'},
    {major:'高铁',minor:'地铁'},
    {major:'橙汁',minor:'柠檬'},
    {major:'轮船',minor:'地铁'},
    {major:'牙刷',minor:'牙膏'}
  ];
  const ai=mock(undefined,n=>pairs[n-1]);
  const opts={env,folder,transport:ai.transport};
  let call=await openServer(t,opts);
  for(const [i,mode] of ['mixed','mixed','openai'].entries()){
    if(i===2)call=await openServer(t,opts);
    const firstRow=ai.rows.length,firstJudge=ai.judges.length;
    const g=await call('/start',{mode,seed:609,...(i===0?{reversed:true}:{})});
    const result=await finished(call,g.id);
    assert.equal(result.error,'');
    assert.equal(g.judge,'ai');
    assert.equal(ai.judges.length,[1,4,7][i]);
    if(i===0)assert.deepEqual(g.models,['test-ds','test-gpt','test-ds','test-gpt','test-ds','test-gpt']);
    if(i===2)assert.deepEqual(g.models,Array(6).fill('test-gpt'));
    const end=result.events.at(-1);
    const accepted=pairs[ai.judges.length-1];
    assert.deepEqual(new Set(end.words),new Set([accepted.major,accepted.minor,'白板']));
    const audit=JSON.parse(fs.readFileSync(path.join(folder,g.id+'.json'),'utf8')).audit;
    const checks=audit.filter(x=>x.task==='pair');
    assert.deepEqual(checks.map(x=>x.ok),i===0?[true]:[false,false,true]);
    const prompt=JSON.stringify(ai.judges[firstJudge].messages);
    for(const old of [pairs[0],pairs[3]].slice(0,i)){
      for(const w of [old.major,old.minor]){
        assert.ok(prompt.includes(w));
        for(const r of ai.rows.slice(firstRow))assert.ok(!JSON.stringify(r.messages).includes(w));
      }
    }
    assert.deepEqual(ai.rows[firstRow].v.公开记录,[{type:'deal',round:1},{type:'round',round:1}]);
    for(const {seat,model} of ai.rows.slice(firstRow))assert.equal(model,g.models[seat-1]);
  }
  for(const j of ai.judges){
    assert.equal(j.model,'test-ds');
    assert.equal(j.url,'https://api.deepseek.com/chat/completions');
    assert.doesNotMatch(JSON.stringify(j.messages),/roleMap|候选座位|自己的牌|公开记录|test-gpt|test-ds/);
  }
});

test('重复或无效题最多三次，出题失败不发牌、不调用选手、不写完局',async t=>{
  const env=fakeKeys();
  const ai=mock();
  const c=await openServer(t,{env,transport:ai.transport});
  const g=await c('/start',{mode:'mixed'});
  assert.equal((await finished(c,g.id)).error,'');
  const players=ai.rows.length;
  const repeat=await c('/start',{mode:'mixed'});
  const p=await finished(c,repeat.id);
  assert.deepEqual(p.events,[]);
  assert.match(p.error,/出题/);
  assert.equal(ai.judges.length,4);
  assert.equal(ai.rows.length,players);
  await c('/card?id='+repeat.id+'&seat=1',undefined,409);
  assert.equal((await c('/last')).id,g.id);
  assert.equal((await c('/history')).games.length,1);
  for(const status of [200,401]){
    let calls=0;
    const invalid=async()=>{
      calls++;
      return Response.json({choices:[{message:{content:'{}'}}]},{status});
    };
    const b=await openServer(t,{env,transport:invalid});
    const x=await b('/start',{mode:'deepseek'});
    const result=await finished(b,x.id);
    assert.match(result.error,/出题/);
    assert.deepEqual(result.events,[]);
    assert.equal(calls,status===200?3:1);
    await b('/last',undefined,404);
  }
});

test('停止出题会取消请求，拒绝重入，选手出错时不代投、不写完局',async t=>{
  const env=fakeKeys();
  const stalled=async(url,opts)=>new Promise((_,reject)=>opts.signal.addEventListener('abort',()=>reject(Error('stopped')),{once:true}));
  const c=await openServer(t,{env,transport:stalled});
  const {id}=await c('/start',{mode:'mixed',judge:'ai'});
  assert.deepEqual(await c('/history'),{games:[]});
  await c('/start',{mode:'mixed'},409);
  await c('/card?id='+id+'&seat=1',undefined,409);
  await c('/stop',{id});
  assert.deepEqual(await c('/history'),{games:[]});
  const p=await finished(c,id);
  assert.deepEqual(p.events,[]);assert.ok(p.error);
  await c('/last',undefined,404);
  let calls=0;
  const broken=async()=>{
    const content=++calls===1?{major:'牙刷',minor:'牙膏'}:{};
    return Response.json({choices:[{message:{content:JSON.stringify(content)}}]});
  };
  const b=await openServer(t,{env,transport:broken});
  const x=await b('/start',{mode:'deepseek'});
  const result=await finished(b,x.id);
  assert.ok(result.error);
  assert.deepEqual(result.events.map(e=>e.type),['deal','round']);
  assert.equal(calls,3);
  await b('/last',undefined,404);
});

test('出题成功后中途停局，重启服务仍排除刚发过的词',async t=>{
  const ai=mock(undefined,n=>n<3?{major:'雨伞',minor:'雨衣'}:{major:'枕头',minor:'抱枕'});
  let blocked=false;
  const transport=(url,opts)=>{
    if(ai.judges.length===1 && !blocked){
      blocked=true;
      return new Promise((_,reject)=>opts.signal.addEventListener('abort',()=>reject(Error('stopped')),{once:true}));
    }
    return ai.transport(url,opts);
  };
  const folder=workspace(t);
  let call=await openServer(t,{env:fakeKeys(),transport,folder});
  const first=await call('/start',{mode:'mixed'});
  const pending=await call('/poll?id='+first.id);
  assert.equal(pending.done,false);
  assert.deepEqual(pending.events.map(e=>e.type),['deal','round']);
  await call('/stop',{id:first.id});
  assert.deepEqual(await call('/history'),{games:[]});
  call=await openServer(t,{env:fakeKeys(),transport,folder});
  const next=await call('/start',{mode:'mixed'});
  const game=await finished(call,next.id);
  assert.equal(game.error,'');
  assert.equal(ai.judges.length,3);
  assert.deepEqual(new Set(game.events.at(-1).words),new Set(['枕头','抱枕','白板']));
  assert.deepEqual((await call('/history')).games.map(g=>g.id),[next.id]);
});

test('本机 JSON API、增量轮询、单席看牌、错误校验、切断来源站点、重启回放',async t=>{
  const folder=workspace(t);
  const c=await openServer(t,{folder,env:fakeKeys(),transport:mock().transport});
  await c('/last',undefined,404);
  await c('/health',undefined,403,{Origin:'https://example.org'});
  const g=await c('/start',{mode:'mixed',seed:42});
  const p=await finished(c,g.id);
  assert.equal(p.events[0].type,'deal');
  assert.deepEqual((await c('/poll?id='+g.id+'&from=3')).events,p.events.slice(3));
  for(const seat of SEATS)assert.deepEqual(await c('/card?id='+g.id+'&seat='+seat),{word:p.events.at(-1).words[seat-1]});
  await c('/card?id='+g.id+'&seat=0',undefined,400);
  await c('/poll?id='+g.id+'&from=-1',undefined,400);
  await c('/poll?id=../.env',undefined,404);
  await c('/stop',{},400);
  await c('/card?id='+g.id+'&seat=1&seat=2',undefined,400);
  await c('/card?id='+g.id+'&seat=1.0',undefined,400);
  await c('/poll?id='+g.id+'&from=0x2',undefined,400);
  await c('/poll?id='+g.id+'&id='+g.id,undefined,400);
  await c('/start',{mode:'mixed',rematchOf:g.id},400);
  await c('/stop',{id:g.id});
  const replay=await openServer(t,{folder});
  assert.deepEqual(await replay('/last'),{...g,rounds:p.events.at(-1).round});
  assert.deepEqual(await replay('/poll?id='+g.id),p);
});

test('历史仅给无剧透的最近二十个完局，按时间倒序，重启后可选早于最近一局的档',async t=>{
  const folder=workspace(t);
  const generated=n=>({major:'甲'+String.fromCodePoint(0x4e00+n),minor:'乙'+String.fromCodePoint(0x4e00+n)});
  const ai=mock(undefined,generated);
  const c=await openServer(t,{folder,env:fakeKeys(),transport:ai.transport});
  assert.deepEqual(await c('/history'),{games:[]});
  const archive=[];
  for(let i=0;i<42;i++){
    const g=await c('/start',{mode:'deepseek',seed:i,questions:1});
    const result=await finished(c,g.id);
    assert.equal(result.error,'');
    archive.unshift({...g,rounds:result.events.at(-1).round});
  }
  const item=archive[8],f=path.join(folder,item.id+'.json');
  const legacy=JSON.parse(fs.readFileSync(f,'utf8'));
  delete legacy.reversed;
  delete legacy.questions;
  for(const event of legacy.events) {
    delete event.index;
    delete event.total;
  }
  fs.writeFileSync(f,JSON.stringify(legacy));
  for(const damaged of [null,{done:false},{error:'已停止'},{events:[]},{models:[{raw:'秘密'}]}, {mode:'demo'},{judge:'local'}]){
    const id=randomUUID();
    fs.writeFileSync(path.join(folder,id+'.json'),damaged?JSON.stringify({...legacy,...damaged,id}):'{');
  }
  const replay=await openServer(t,{folder});
  const history=await replay('/history');
  assert.equal(history.games.length,20);
  assert.deepEqual(history.games.map(x=>x.createdAt),archive.slice(0,20).map(x=>x.createdAt));
  assert.ok(history.games.some(x=>x.id===item.id && x.reversed===false));
  assert.deepEqual(history.games[0],await replay('/last'));
  for(const g of history.games){
    assert.deepEqual(Object.keys(g).sort(),['id','mode','models','judge','createdAt','reversed','rounds','questions','byRole'].sort());
    assert.equal(g.byRole,false);
    assert.equal(g.questions,1);
    assert.deepEqual(g,archive.find(old=>old.id===g.id));
  }
  assert.deepEqual((await replay('/poll?id='+item.id)).events,legacy.events);
  assert.deepEqual(await replay('/history'),history);
  await replay('/history',undefined,403,{Origin:'https://example.org'});
  const fresh=mock(undefined,n=>generated([22,1,43][n-1]));
  const next=await openServer(t,{folder,env:fakeKeys(),transport:fresh.transport});
  const game=await next('/start',{mode:'mixed'});
  assert.equal((await finished(next,game.id)).error,'');
  assert.equal(fresh.judges.length,3,'重启后仍须拒绝倒数第 21 局和超出提示长度的第 1 局旧题');
  const prompt=JSON.stringify(fresh.judges[0].messages);
  assert.ok(!prompt.includes(generated(1).major));
  for(let n=3;n<=42;n++){
    const {major,minor}=generated(n);
    assert.ok(prompt.includes(major) && prompt.includes(minor));
  }
});

function checkExchanges(events,questions) {
  const alive=new Set(SEATS);
  const expected=questions==='all'?SEATS.length:questions;
  assert.equal(events.filter(e=>e.type==='ask').length,expected);
  assert.equal(events.filter(e=>e.type==='reply').length,expected);
  for(let round=1;round<=events.at(-1).round;round++) {
    const items=events.filter(e=>e.round===round);
    const total=round===1?expected:0;
    const start=items.findIndex(e=>e.type==='round')+1;
    assert.ok(start>0);
    const descriptions=items.slice(start,start+alive.size);
    assert.ok(descriptions.every(e=>e.type==='say' && !e.defense));
    assert.deepEqual(new Set(descriptions.map(e=>e.seat)),alive);
    let cursor=start+alive.size;
    const askers=new Set();
    for(let index=1;index<=total;index++){
      const e=items[cursor++],r=items[cursor++];
      assert.deepEqual([e.type,e.index,e.total],['ask',index,total]);
      assert.ok(alive.has(e.seat) && alive.has(e.target));
      assert.notEqual(e.seat,e.target);
      askers.add(e.seat);
      assert.deepEqual([r.type,r.seat,r.target,r.index,r.total],['reply',e.target,e.seat,index,total]);
    }
    assert.equal(items[cursor].type,'vote');
    assert.equal(askers.size,total);
    if(round===1 && questions==='all')assert.deepEqual(askers,alive);
    alive.delete(items.find(e=>e.type==='out').seat);
  }
}

test('按身份派模型，逐席视野隔离，实战和回放到终局才揭示型号，支持双人和全员质疑',async t=>{
  const env=fakeKeys();
  const keys={平民:'civil',卧底:'spy',白板:'blank'};
  for(const [questions,roleMap] of [
    ['all',{civil:'deepseek',spy:'openai',blank:'openai'}],
    [2,{civil:'openai',spy:'deepseek',blank:'openai'}]
  ]){
    const folder=workspace(t);
    const ai=mock('看着你这话就可疑。');
    const create=await openServer(t,{env,folder,transport:ai.transport});
    const g=await create('/start',{mode:'mixed',judge:'ai',questions,roleMap,seed:907});
    const result=await finished(create,g.id);
    assert.equal(result.error,'');
    const actual=result.events.at(-1);
    assert.equal(actual.type,'end');
    const replay=await openServer(t,{folder});
    assert.deepEqual(await replay('/poll?id='+g.id),result);
    const last=await replay('/last');
    assert.deepEqual(last,{...g,rounds:actual.round});
    assert.deepEqual((await replay('/history')).games,[last]);
    assert.equal(ai.judges.length,1);
    assert.equal(g.byRole,true);
    assert.equal(g.reversed,false);
    assert.equal(g.questions,questions);
    assert.deepEqual(g.models,Array(6).fill('隐藏'));
    const publicData=JSON.stringify([g,result.events.slice(0,-1)]);
    assert.doesNotMatch(publicData,/test-gpt|test-ds|roleMap|providers|openai|deepseek/);
    const expected=actual.roles.map(role=>roleMap[keys[role]]==='openai'?'test-gpt':'test-ds');
    assert.deepEqual(actual.models,expected);
    assert.deepEqual(new Set(ai.rows.map(r=>r.seat)),new Set(SEATS));
    for(const row of ai.rows){
      assert.equal(row.model,expected[row.seat-1]);
      assert.equal(row.url.includes('openai.com'),row.model==='test-gpt');
      assert.doesNotMatch(JSON.stringify(row.messages),/roleMap|providers|models|byRole|test-gpt|test-ds|openai|deepseek/);
      assert.equal(row.v.自己的牌,actual.words[row.seat-1]);
    }
    checkExchanges(result.events,questions);
  }
});

test('拒绝不完整身份配置、冲突参数和非法质疑人数，实战支持单模型全员质疑',async t=>{
  const roleMap={civil:'deepseek',spy:'openai',blank:'openai'};
  const options={mode:'mixed',roleMap};
  const call=await openServer(t);
  for(const bad of [{mode:'demo'},{mode:'openai'},{reversed:false},{reversed:true},{rematchOf:randomUUID()}])
    await call('/start',{...options,...bad},400);
  for(const map of [null,[],{},42,'deepseek',{civil:'openai',spy:'openai'},{...roleMap,extra:'deepseek'},
    {...roleMap,civil:'google'},{...roleMap,blank:['openai']},{...roleMap,spy:1}]){
    await call('/start',{mode:'mixed',roleMap:map},400);
  }
  for(const questions of [0,3,-1,1.5,'1','2','ALL',false,[],{},null])
    await call('/start',{mode:'mixed',questions},400);
  await call('/start',{mode:'mixed',rematchOf:randomUUID(),questions:1},400);
  await call('/start',options,422);
  const ai=mock('先让我想想。');
  const single=await openServer(t,{env:{...fakeKeys(),OPENAI_API_KEY:''},transport:ai.transport});
  await single('/start',options,422);
  assert.equal(ai.rows.length,0);
  const h=await single('/start',{mode:'deepseek',judge:'ai',questions:'all',seed:108});
  assert.equal(h.byRole,false);
  assert.equal(h.questions,'all');
  assert.deepEqual(h.models,Array(6).fill('test-ds'));
  const result=await finished(single,h.id);
  assert.equal(result.error,'');
  checkExchanges(result.events,'all');
});

test('Astra 中推理独立请求，Flash 高推理，保留公开答案不存推理文本',async()=>{
  const configured=bindings({...fakeKeys(),OPENAI_MODEL:'gpt-6.3-astra',DEEPSEEK_MODEL:'deepseek-flash'});
  const audit=[];
  const transport=async(url,req)=>{
    const body=JSON.parse(req.body);
    if(url==='https://api.openai.com/v1/responses'){
      assert.deepEqual(body.reasoning,{effort:'medium'});
      assert.equal(body.store,false);
      assert.equal(body.text.format.strict,true);
      assert.equal(body.text.format.type,'json_schema');
      assert.equal(body.input[0].role,'system');
      assert(!body.previous_response_id);
      const content={mask_say:{text:'拿勺子吃。'},mask_ask:{target:2,text:'冬天你也吃？'},mask_vote:{target:2},
        mask_reply:{text:'我家爱吃。'},mask_guess:{text:'西瓜'}}[body.text.format.name];
      assert.deepEqual(Object.keys(content).sort(),[...body.text.format.schema.required].sort());
      return Response.json({model:body.model,output:[{type:'reasoning',summary:['private-trace']},
        {role:'assistant',type:'message',content:[{type:'output_text',text:JSON.stringify(content)}]}]});
    }
    assert.equal(url,'https://api.deepseek.com/chat/completions');
    assert.equal(body.reasoning_effort,'high');
    assert.equal(body.thinking.type,'enabled');
    assert.equal(body.response_format.type,'json_object');
    const content=body.messages[0].content.includes('你是2号')?{text:'切开就想吃。'}:{major:'西瓜',minor:'甜瓜'};
    return Response.json({model:body.model,choices:[{message:{reasoning_content:'private-trace',content:JSON.stringify(content)}}]});
  };
  const ai=playerAI({configured,providers:['openai','deepseek'],transport,signal:new AbortController().signal,audit});
  const v={seat:1,word:'西瓜',round:1,history:[],alive:[1,2,3,4,5,6]};
  assert.deepEqual(await ai.pair(),['西瓜','甜瓜']);
  assert.equal(audit[0].provider,'deepseek');
  for(const task of ['say','ask','reply','vote','guess'])await ai.act(task,v,{candidates:[2,3],askedBy:2});
  await ai.act('say',{...v,seat:2});
  assert.equal(audit.length,7);
  assert(audit.every(row=>row.ok && row.effort===(row.provider==='openai'?'medium':'high')));
  assert.doesNotMatch(JSON.stringify(audit),/private-trace|fake-a|fake-b/);
});


test('真人接替随机一号，独立词牌、轮次防重、任意点名、白板猜词和回放',async t=>{
  for(const [seed,role,word] of [[0,'平民','橙汁'],[4,'白板','白板'],[10,'卧底','汽水']]){
    const folder=workspace(t);
    const bot=mock();
    const call=await openServer(t,{folder,env:fakeKeys(),transport:bot.transport});
    const roleMap={civil:'split',spy:'openai',blank:'deepseek'};
    const {id,playerKey}=await call('/start',{mode:'mixed',human:true,seed,roleMap});
    const headers={'X-Player':playerKey};
    const poll=()=>call('/poll?id='+id,undefined,200,headers);
    assert(!(await call('/poll?id='+id)).private);
    await call('/card?id='+id+'&seat=2',undefined,403);
    const seen=[];
    for(let n=0;n<80;n++){
      const p=await poll();
      if(p.done)break;
      const q=p.private.pending;
      if(!q){await delay(5);continue;}
      assert.equal(p.private.word,word);
      assert.deepEqual(Object.keys(p.private).sort(),['pending','word']);
      assert(!q.candidates?.includes(1));
      const body={id,turn:q.turn,text:q.task==='guess'?'橙汁':'我有点不同的想法',target:q.candidates?.at(-1)};
      if(!seen.length){
        await call('/action',body,403);
        await call('/action',{...body,turn:'stale'},409,headers);
        await call('/action',{...body,text:word},400,headers);
      }
      if(q.candidates)await call('/action',{...body,target:1},400,headers);
      await call('/action',body,200,headers);
      seen.push(q.task);
    }
    const p=await finished(call,id);
    assert.equal(p.error,'');
    assert.equal(p.events.at(-1).roles[0],role);
    assert.equal(seen.filter(a=>a==='ask').length,1);
    assert.equal(seen.filter(a=>a==='reply').length,5);
    assert(seen.includes('vote'));
    assert.equal(seen.includes('guess'),role==='白板');
    assert(bot.rows.every(r=>r.seat!==1));
    const saved=fs.readFileSync(path.join(folder,id+'.json'),'utf8');
    assert(!saved.includes(playerKey));
    const g=JSON.parse(saved);
    assert.equal(g.models[0],'human');
    const count=g.models.filter(m=>m==='test-gpt').length;
    assert(role==='平民'?[2,3].includes(count):count===(role==='卧底'?2:3));
    assert(!(await call('/last')).playerKey);
  }
});

test('真人等待时退局可立即重开，观战的四个平民分成两组',async t=>{
  const bot=mock(undefined,n=>n===1?{major:'汽水',minor:'橙汁'}:{major:'茶壶',minor:'水杯'});
  const call=await openServer(t,{env:fakeKeys(),transport:bot.transport});
  const opts={mode:'mixed',roleMap:{civil:'split',spy:'openai',blank:'deepseek'}};
  await call('/start',{...opts,human:1},400);
  const {id}=await call('/start',{...opts,human:true});
  await call('/stop',{id});
  const next=await call('/start',opts);
  const e=(await finished(call,next.id)).events.at(-1);
  assert.equal(e.models.filter((m,i)=>e.roles[i]==='平民'&&m==='test-ds').length,2);
  assert.equal(e.models.filter((m,i)=>e.roles[i]==='平民'&&m==='test-gpt').length,2);
  assert.equal(e.models[e.roles.indexOf('卧底')],'test-gpt');
  assert.equal(e.models[e.roles.indexOf('白板')],'test-ds');
});
