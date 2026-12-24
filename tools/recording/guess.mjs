// Cut a public, spoiler-free first ballot prompt from a recording with event timings.
// No model traffic. The full input, subtitles and private history are left untouched.
import fs from 'node:fs';
import path from 'node:path';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';

function events(file) {
  if(path.extname(file).toLowerCase()!=='.mp4') throw Error('请拖入游戏录制的 MP4 文件。');
  const meta=JSON.parse(fs.readFileSync(file.slice(0,-4)+'.json','utf8').replace(/^\uFEFF/,''));
  const list=meta.timeline;
  const vote=list?.find(v=>v.event==='vote');
  if(!meta.complete || !Number.isFinite(vote?.at) || vote.round!==1 ||
     vote.at<4 || vote.at>900 || list[0].event!=='deal' || list.filter(v=>v.event==='say' && v.at<vote.at).length<6)
    throw Error('缺少完整首轮时间线，请选择带有投票时间线的完整对局。');
  return {vote,meta};
}
function newest(){
  const folder=execFileSync('powershell.exe',['-NoProfile','-Command',"[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false);[Environment]::GetFolderPath('MyVideos')"],{encoding:'utf8',windowsHide:true}).trim();
  const dir=path.join(folder,'谁是卧底录像');
  if(fs.existsSync(dir)){
    const all=fs.readdirSync(dir).filter(f=>f.endsWith('.mp4')&&!f.includes('竞猜')).map(f=>path.join(dir,f));
    all.sort((a,b)=>fs.statSync(b).mtimeMs-fs.statSync(a).mtimeMs);
    for(const f of all){try{events(f);return f}catch{}}
  }
  throw Error('系统视频目录没有可用的整局录像。也可以把带同名 JSON 的 MP4 拖到本工具上。');
}
function stamp(t){
  const ms=Math.round(t*1000);
  return new Date(ms).toISOString().slice(11,23).replace('.',',');
}
try{
  const file=process.argv[2]?path.resolve(process.argv[2]):newest();
  const {vote,meta}=events(file);
  let dest=file.slice(0,-4)+'-竞猜';
  let suffix=1;
  while(fs.existsSync(dest+'.mp4')||fs.existsSync(dest+'.srt')) dest=file.slice(0,-4)+'-竞猜-'+(++suffix);
  // Freeze inside the voting question, before any ledger entries in both programme versions.
  const anchor=vote.at, stop=anchor+1.07, end=anchor+3.5;
  const bed=fileURLToPath(new URL('../../client/assets/audio/ballot.wav',import.meta.url));
  const filter=[
    '[0:v]trim=end='+stop+',setpts=PTS-STARTPTS,tpad=stop_mode=clone:stop_duration=2.43,fps=30[v]',
    '[0:a]atrim=end='+(anchor+.1)+',afade=t=out:st='+(anchor-.04)+':d=0.14,asetpts=PTS-STARTPTS[a]',
    '[1:a]atrim=end=3.5,volume=-7dB,afade=t=in:st=0:d=0.10,afade=t=out:st=3.1:d=0.4,adelay='+Math.round(anchor*1000)+':all=1[b]',
    '[a][b]amix=inputs=2:normalize=0:duration=longest[s]'
  ].join(';');
  execFileSync('ffmpeg',['-v','error','-n','-nostdin','-i',file,'-i',bed,'-filter_complex',filter,
    '-map','[v]','-map','[s]','-t',String(end),'-c:v','libx264','-preset','veryfast','-crf','17','-pix_fmt','yuv420p',
    '-c:a','aac','-b:a','192k','-movflags','+faststart',dest+'.mp4'],{windowsHide:true,stdio:'inherit'});
  const lines=meta.subtitles.filter(row=>row[0]<anchor);
  fs.writeFileSync(dest+'.srt',lines.map(([a,b,t],i)=>(i+1)+'\n'+stamp(a)+' --> '+stamp(Math.min(b,anchor))+'\n'+t+'\n\n').join(''),{flag:'wx'});
  console.log('竞猜片段已导出 '+dest+'.mp4  '+end.toFixed(2)+' 秒');
}catch(err){
  console.error(err.code==='ENOENT'?'请检查 FFmpeg、输入文件及同名 JSON。':err.message);
  process.exitCode=1;
}

