// Integration fixture: give Godot an isolated, in-memory pair of model providers.
// Only listens on a loopback port assigned for this run.
import { createHost } from '../../server/index.js';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import fs from 'node:fs';
import assert from 'node:assert/strict';
const root=fileURLToPath(new URL('../..',import.meta.url));
fs.mkdirSync(path.join(root,'qa'),{recursive:true});
const folder=fs.mkdtempSync(path.join(root,'qa','cast-'));
const env={DEEPSEEK_API_KEY:'stub', OPENAI_API_KEY:'stub',DEEPSEEK_MODEL:'deepseek-flash',OPENAI_MODEL:'gpt-6.3-astra'};
const words=[];
let requests=0, rounds=0, major, minor;
const winners=['白板','白板','白板','平民','卧底'];
const transport=async(_url,req)=>{
    ++requests;
    const payload=JSON.parse(req.body);
    const {model}=payload;
    const messages=payload.input??payload.messages;
    const astra=model==='gpt-6.3-astra';
    if(astra)assert.equal(payload.reasoning.effort,'medium');
    else assert.equal(payload.reasoning_effort,'high');
    assert.doesNotMatch(JSON.stringify(messages),/efforts|roleMap|providers|models|gpt-6\.3|deepseek-flash|openai/i);
    const num=Number(messages[0].content.match(/你是(\d)号/)?.[1]);
    let answer;
    if(!num){
        assert.equal(model,'deepseek-flash');
        assert(rounds<winners.length,'unexpected extra pair request');
        if(rounds)assert(messages[1].content.includes(major)&&messages[1].content.includes(minor));
        const suffix='甲乙丙丁戊'[rounds++];
        major='主词'+suffix;
        minor='副词'+suffix;
        words.length=0;
        answer={major,minor};
    }else{
        const v=JSON.parse(messages[1].content);
        if(v.自己的牌!==undefined)words[num-1]=v.自己的牌;
        assert([major,minor,'白板'].includes(words[num-1]));
        assert.equal(model,words[num-1]===major?'deepseek-flash':'gpt-6.3-astra');
        if(v.其他在场者的发言){
            assert(!Object.hasOwn(v,'自己的牌'));
            assert(v.其他在场者的发言.every(e=>e.seat!==num));
            answer={text:major};
        }else if(v.行动.startsWith('从候选'))answer={target:v.候选座位[0],text:'你有什么证据呢？'};
        else if(v.行动.startsWith('从合法')){
            const target=winners[rounds-1]==='卧底'?(v.轮次===1?'白板':major):(v.轮次===1?minor:'白板');
            const goal=v.在场.find(seat=>words[seat-1]===target);
            assert(goal);
            answer={target:v.候选座位.includes(goal)?goal:v.候选座位[0]};
        }else if(v.行动.startsWith('你是刚出局'))answer={text:winners[rounds-1]==='白板'?major:'猜错'};
        else answer={text:'我喜欢在夏天买这个。'};
    }
    if(astra)return Response.json({model,output:[{type:'message',role:'assistant',content:[{type:'output_text',text:JSON.stringify(answer)}]}]});
    return Response.json({model,choices:[{message:{content:JSON.stringify(answer)}}]});
};
const host=createHost({env:{...env,WD_BLIND_ESTIMATE:'1'},folder,transport});
host.listen(0,'127.0.0.1');
await once(host,'listening');
try{
    const clean={};
    for(const name of ['Path','SystemRoot','APPDATA','LOCALAPPDATA','TEMP','TMP','USERPROFILE','WINDIR'])if(process.env[name])clean[name]=process.env[name];
    const port=String(host.address().port);
    for(const [script,expected] of [['check-lineup.gd',2],['check-series.gd',5]]){
        const child=spawn(process.argv[2]||'godot.exe',['--headless','--path',path.join(root,'client'),
            '--script',path.join(root,'tools','qa',script)],{
            cwd:root,windowsHide:true,timeout:60000,stdio:'inherit',
            env:{...clean,WD_PORT:port,WD_VOICE_PORT:'1',WD_TEST_LINEUP:port,GODOT_SILENCE_ROOT_WARNING:'1'}});
        const [status]=await once(child,'exit');
        assert.equal(status,0,script+' failed');
        assert.equal(rounds,expected,script+' did not request exactly one fresh pair per match');
    }
    assert(requests>60);
    console.log('PASS synthetic requests:',requests,'fresh pairs:',rounds);
}finally{
    host.cancel();
    host.close();
    host.closeAllConnections();
    for(const f of fs.readdirSync(folder)){
        if(['last.txt','dealt-words.txt'].includes(f)||/^[a-f0-9-]{36}\.json$/.test(f))fs.unlinkSync(path.join(folder,f));
    }
    fs.rmdirSync(folder);
}

