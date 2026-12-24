import {createHost} from '../../server/index.js';
import {once} from 'node:events';
import {spawn} from 'node:child_process';
import {mkdtempSync,rmSync} from 'node:fs';
import {resolve} from 'node:path';
import {tmpdir} from 'node:os';
import assert from 'node:assert/strict';
const folder=mkdtempSync(resolve(tmpdir(),'cat-game-'));
let invalid=0,firstVotes=0;
const host=createHost({folder,env:{DEEPSEEK_API_KEY:'mock',OPENAI_API_KEY:'mock',OPENAI_MODEL:'mock-gpt'},transport:async(url,req)=>{
  const {messages,model}=JSON.parse(req.body);
  const n=Number(messages[0].content.match(/你是(\d)号/)?.[1]);
  assert.notEqual(n,1);
  let answer={major:'橙汁',minor:'汽水'};
  if(n){
    const v=JSON.parse(messages[1].content);
    answer={text:'我会在夏天买它。'};
    if(v.行动.startsWith('从候选'))answer={target:1,text:'你平时会怎么选？'};
    if(v.行动.startsWith('从合法'))answer={target:v.轮次>1?(v.候选座位.includes(5)?5:v.候选座位[0]):v.候选座位.length===5&&[3,4].includes(n)?2:1};
    if(v.行动.startsWith('从合法') && v.候选座位.length===5){
      firstVotes++;
      if(n===6 && invalid++<3)answer={target:6};
    }
    if(v.行动.startsWith('你是刚出局'))answer={text:'橙汁'};
  }
  return Response.json({model,choices:[{message:{content:JSON.stringify(answer)}}]});
}});
host.listen(0,'127.0.0.1');
await once(host,'listening');
try{
  const port=String(host.address().port);
  const visual=process.argv.includes('--visual');
  const clean={};
  for(const name of ['Path','SystemRoot','APPDATA','LOCALAPPDATA','TEMP','TMP','USERPROFILE','WINDIR'])if(process.env[name])clean[name]=process.env[name];
  const child=spawn('godot_console.exe',[...(visual?['--resolution','1152x648']:['--headless']),'--path','client','--script',resolve('tools/qa/check-player.gd')],{
    windowsHide:true,timeout:60000,stdio:'inherit',env:{...clean,WD_PRESET:'split',WD_PORT:port,WD_TEST_PLAYER:port,WD_TEST_CIVIL:process.argv.includes('--civil')?'1':'',WD_VOICE_PORT:process.argv.includes('--voice')?'3918':'1',WD_SERIES:'',WD_PORTRAIT:process.argv.includes('--portrait')?'1':'',WD_SHOTS:visual?'1':''}});
  const [code]=await once(child,'exit');
  assert.equal(code,0);
  assert.equal(firstVotes,8,'only seat 6 should repeat the initial vote');
}finally{
  host.cancel();host.close();host.closeAllConnections();
  rmSync(folder,{recursive:true,force:true});
}
