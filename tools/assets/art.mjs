import fs from 'node:fs'
const save=(id,w,h,body)=>fs.writeFileSync(new URL('../../client/assets/stage/'+id+'.svg',import.meta.url),'<svg xmlns="http://www.w3.org/2000/svg" width="'+w+'" height="'+h+'" viewBox="0 0 '+w+' '+h+'">'+body+'</svg>')
const repeat=(n,f)=>Array.from({length:n},(_,i)=>f(i)).join('')
const gold='#efc881'
const rays=(n,r,l,w=1)=>repeat(n,i=>`<path transform="rotate(${i*360/n})" d="M 0 -${r}v -${l*(i%3?0.52:1)}" stroke-width="${w}"/>`)
const ring=(r,w=1)=>`<circle r="${r}" stroke-width="${w}"/>`
const eye=`<g stroke="${gold}" stroke-width="5" stroke-linecap="round" fill="none"><path d="M-94 0 Q0 -91 94 0 Q0 91 -94 0 Z"/><path d="M-74 16L0 75 74 16 M-74 -16L0 -75 74 -16" stroke-width="2"/>${ring(29,4)}<path d="M0 -22L11 0 0 22 -11 0 Z" fill="${gold}" stroke="none"/><path d="M-100 0h-28m228 0h28M0 -82v-24m0 188v24" stroke-width="3"/></g>`
save("icon",256,256,'<rect width="256" height="256" rx="56" fill="#112423"/><g transform="translate(128 128) scale(.88)">'+eye+'</g>')
const corner=(x,y,sx,sy)=>`<g transform="translate(${x} ${y}) scale(${sx} ${sy})" stroke-width="2" fill="none"><path d="M0 85V0H85 M0 67L67 0M12 82V12H82 M12 12Q30 70 62 12 M12 12Q70 30 12 62"/><path d="M20 20L40 25 50 50 25 40Z" fill="${gold}"/><circle cx="70" cy="70" r="5"/></g>`
save("card",512,768,`<rect width="512" height="768" fill="#111d29"/><g stroke="${gold}" fill="none"><rect x="13" y="13" width="486" height="742" rx="28" stroke-width="7"/><rect x="28" y="28" width="456" height="712" rx="18" stroke-width="2"/>${corner(44,44,1,1)+corner(468,44,-1,1)+corner(44,724,1,-1)+corner(468,724,-1,-1)}
<g transform="translate(256 384)"><path d="M0 -325L207 0 0 325 -207 0Z M0 -301 L194 0 0 301 -194 0Z" stroke-width="3"/>
${repeat(8,i=>`<ellipse rx="165" ry="225" transform="rotate(${22.5*i})" opacity=".35"/>`)}${ring(155,4)+ring(137,2)+rays(60,158,39,3)}
<g transform="scale(1.23)">${eye}</g><path d="M0 -285L17 -250 0 -215 -17 -250Z M0 285L17 250 0 215 -17 250Z" fill="${gold}"/></g></g>`)
save("inlay",1536,1536,`<g transform="translate(768 768)" stroke="${gold}" fill="none">${ring(715,5)+ring(700,2)+rays(180,650,35,2)+ring(600,2)+ring(585,5)+ring(440,3)}
${repeat(16,i=>`<path transform="rotate(${i*22.5})" d="M-109 -556L0 -355 109 -556 0 -630 Z M0 -560L22 -512 0 -470 -22 -512Z" stroke-width="3"/>`)}
${rays(80,350,78,3)}<g transform="scale(2.6)">${eye}</g></g>`)

