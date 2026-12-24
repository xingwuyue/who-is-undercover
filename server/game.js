'use strict';
const { randomInt } = require('node:crypto');
const SEATS = [1,2,3,4,5,6];
const NAMES = ['招财猫','悟空','八戒','狐狸','小丑','夜枭'];
const CIV = '平民', SPY = '卧底', WHITE = '白板';
const MAX_ROUNDS=3;
const label = seat => seat + '号';
function shuffled(list, pick) {
  const a = list.slice();
  for (let i=a.length-1; i>0; i--) {
    const j = pick(i+1);
    [a[i],a[j]] = [a[j],a[i]];
  }
  return a;
}
function random(seed) {
  if (seed === undefined) return n => randomInt(n);
  let state = seed >>> 0;
  return n => {
    state = (state+0x6D2B79F5)|0;
    let t = Math.imul(state ^ (state>>>15), 1|state);
    t = (t+Math.imul(t^(t>>>7),61|t))^t;
    return Math.floor((((t^(t>>>14))>>>0)/4294967296)*n);
  };
}
const eligible = (alive, self) => alive.filter(x=>x!==self);
function checkVotes(votes, alive, candidates) {
  if (!Array.isArray(votes) || votes.length!==alive.length) throw Error('投票数不完整');
  const seen = new Set(), totals = new Map(candidates.map(c=>[c,0]));
  for (const {seat,target} of votes) {
    if (!alive.includes(seat) || seen.has(seat) || target===seat || !totals.has(target))
      throw Error('选票不合法，已停止本局');
    totals.set(target,totals.get(target)+1);
    seen.add(seat);
  }
  const max = Math.max(...totals.values());
  return candidates.filter(c=>totals.get(c)===max);
}

// Only host code receives the full deck. A provider gets one flat seat input + a
// detached copy of settled public actions. The raw state never enters a prompt.
function seatView(session,seat,alive,round) {
  return {
    seat, name:NAMES[seat-1], word:session.words[seat-1],
    alive:alive.slice(), round, history:structuredClone(session.events)
  };
}
function assignRoles(cast) {
  return SEATS.map(s=>s===cast[1]?SPY:s===cast[3]?WHITE:CIV);
}
// The host draws once, then routes each seat to a provider without giving
// the provider access to the table. A remote judge is only asked for words.
function drawOpening(pick) {
  return {roles:assignRoles(shuffled(SEATS,pick))};
}
async function runGame(session, options, live, onEvent = ()=>{}) {
  const {seed,opening,pick=random(seed),questions='all'}=options;
  const {roles}=opening??drawOpening(pick);
  // Seat assignments are host-controlled. Words always come from a new judge request.
  const pair=await live.pair();
  const words = roles.map(r=>r===CIV?pair[0]:r===SPY?pair[1]:WHITE);
  session.words = words;
  const alive = SEATS.slice();
  let round = 1;
  const emit = event => {
    session.signal?.throwIfAborted();
    const item={round,...event};
    session.events.push(item);
    onEvent(item);
  };
  const end = (winner,reason)=>emit({type:'end',winner,reason,words,roles,
    ...(session.efforts?{efforts:session.efforts.slice()}:{}),
    ...(session.roleMap?{models:session.models.slice()}:{})});
  const act = (seat,task,extra={}) => live.act(task,seatView(session,seat,alive,round),extra);
  emit({type:'deal'});
  let first = pick(6);
  if (roles[first]===WHITE) first=(first+1+pick(5))%6;
  for (;round<=MAX_ROUNDS;round++) {
    emit({type:'round'});
    const order = [...alive.slice(first),...alive.slice(0,first)];
    for (const seat of order) {
      const {text}=await act(seat,'say');
      emit({type:'say',seat,text});
    }
    // Each game has a single questioning phase, after the opening descriptions.
    if(round===1) {
      const total=questions==='all'?alive.length:Math.min(questions,alive.length);
      const unasked=alive.slice();
      for(let index=1;index<=total;index++) {
        const [asker]=unasked.splice(pick(unasked.length),1);
        const {target,text}=await act(asker,'ask',{candidates:eligible(alive,asker)});
        emit({type:'ask',seat:asker,target,text,index,total});
        const {text:reply}=await act(target,'reply',{askedBy:asker});
        emit({type:'reply',seat:target,target:asker,text:reply,index,total});
      }
    }

    let candidates=alive.slice(), out;
    for(let ballot=0;ballot<2;ballot++) {
      // Batch commitment: even the slowest seat cannot observe a partial vote.
      const votes = await Promise.all(alive.map(async seat=>{
        const v=await act(seat,'vote',{candidates:eligible(candidates,seat)});
        return {seat,target:v.target};
      }));
      const top = checkVotes(votes,alive,candidates);
      const tied = top.length>1 ? top : [];
      const draw = tied.length && ballot===1 ? top[pick(top.length)] : undefined;
      emit({type:'vote',votes,tied,...(draw?{draw}: {})});
      if(!tied.length || draw) {
        out=draw ?? top[0];
        break;
      }
      candidates=top;
      for(const seat of candidates) {
        const {text}=await act(seat,'defend');
        emit({type:'say',seat,text,defense:true});
      }
    }
    const role=roles[out-1];
    first=alive.indexOf(out);
    if (first<0) throw Error('计票异常，已中止');
    alive.splice(first,1);
    first%=alive.length;
    emit({type:'out',seat:out,role});
    if (role===WHITE) {
      const {text:guess}=await act(out,'guess');
      const correct=guess===pair[0];
      emit({type:'guess',seat:out,text:guess,correct});
      if(correct) return end(WHITE,label(out)+'猜中平民词，绝地翻盘');
    }
    const hidden=alive.filter(s=>roles[s-1]!==CIV);
    if(!hidden.length) return end(CIV,'卧底与白板均已出局');
    if(alive.length-hidden.length===1)
      return end(hidden.length===2?'潜伏者':roles[hidden[0]-1],'场上只剩一名平民');
    if(round===MAX_ROUNDS){
      const winner=roles[hidden[0]-1];
      return end(winner,'三轮结束，'+winner+'仍在场');
    }
  }
  throw Error('轮数异常，已停止本局');
}
module.exports={SEATS,NAMES,checkVotes,runGame,seatView,random,drawOpening};
