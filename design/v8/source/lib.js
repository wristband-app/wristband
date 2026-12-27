const fs=require('fs'),path=require('path');
const INK='#141418',GR='#6E6E7A',OR='#E4410A',LINE='#E9E9EE',FILL='#F4F4F7';
const C={pink:'#FF8FBF',blue:'#3D8BFF',violet:'#9478FF',mint:'#19B88F',yellow:'#F2C230',coral:'#FF5A3C'};
const WM="font-family: 'Bagel Fat One', 'Plus Jakarta Sans', sans-serif; font-weight: 400; letter-spacing: 0;";
const BG="font-family: 'Bricolage Grotesque', 'Plus Jakarta Sans', sans-serif; font-weight: 800; letter-spacing: -0.035em;";
const pat=(p,k=1,c=INK)=>({
 stripes:`repeating-linear-gradient(115deg, ${c} 0 ${5*k}px, transparent ${5*k}px ${14*k}px)`,
 dots:`radial-gradient(${c} ${3.2*k}px, transparent ${3.7*k}px) 0 0 / ${13*k}px ${13*k}px`,
 check:`conic-gradient(${c} 25%, transparent 0 50%, ${c} 0 75%, transparent 0) 0 0 / ${18*k}px ${18*k}px`,
 bars:`repeating-linear-gradient(90deg, ${c} 0 ${4*k}px, transparent ${4*k}px ${10*k}px)`,
 scales:`radial-gradient(circle at 50% 100%, transparent ${5*k}px, ${c} ${5.5*k}px ${8.5*k}px, transparent ${9*k}px) 0 0 / ${19*k}px ${11*k}px`,
 lines:`repeating-linear-gradient(0deg, ${c} 0 ${3*k}px, transparent ${3*k}px ${9*k}px)`}[p]);
const show=(n,v,m,d,y,c,p,s,city)=>({n,v,m,d,y,c:C[c],ck:c,p,s,city});
const SH={
 night:show('Night Fever','Rogers Place','NOV',7,2026,'pink','stripes',9),
 harbor:show('Harbor Lights','The Starlite Room','OCT',18,2026,'blue','dots',10),
 velvet:show('The Velvet Hours','Jubilee Auditorium','SEP',26,2026,'violet','check',8),
 folk:show('Folk Fest','Gallagher Park','AUG',8,2026,'mint','scales',9),
 owl:show('Night Owl Sessions','The Starlite Room','JUN',20,2026,'yellow','bars',7),
 glass:show('Glass Animals Club','Midway','MAY',2,2026,'coral','lines',8),
 paper:show('Paper Tigers','The Starlite Room','MAR',14,2026,'mint','stripes',6),
 winter:show('Winter Light Festival','Churchill Square','FEB',14,2026,'blue','check',8),
 low:show('Low Tide','Midway','NOV',22,2025,'yellow','dots',9),
 sun:show('Sunroom','Jubilee Auditorium','SEP',5,2025,'pink','scales',8),
 cass:show('Cassette Kids','The Starlite Room','JUL',11,2025,'violet','bars',9),
 harbor0:show('Harbor Lights','Rogers Place','APR',19,2025,'coral','dots',7)};
SH.glass.n='Glass Parade';
const ALL=['harbor0','cass','sun','low','winter','paper','glass','owl','folk','velvet','harbor','night'].map(k=>SH[k]); // oldest first
const RANK=['harbor','night','folk','cass','low','velvet','glass','winter','sun','owl','harbor0','paper'].map(k=>SH[k]);
const I={ // 24px stroke icons
 search:'<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>',bell:'<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 21h4"/>',
 feed:'<rect x="4" y="4" width="16" height="7" rx="3.5"/><rect x="4" y="14" width="16" height="6" rx="3"/>',map:'<path d="M12 21s-6.5-5.7-6.5-11a6.5 6.5 0 0 1 13 0C18.500 15.300 12 21 12 21z"/><circle cx="12" cy="10" r="2.300"/>',
 stack:'<ellipse cx="12" cy="6.500" rx="8" ry="3"/><path d="M4 11.500c0 1.700 3.600 3 8 3s8-1.300 8-3M4 16.500c0 1.700 3.600 3 8 3s8-1.300 8-3"/>',
 plus:'<path d="M12 5v14M5 12h14"/>',back:'<path d="M15 5l-7 7 7 7"/>',chev:'<path d="M9 5l7 7-7 7"/>',down:'<path d="M6 9l6 6 6-6"/>',close:'<path d="M6 6l12 12M18 6L6 18"/>',
 share:'<path d="M12 15V4M8 7.500L12 3.500l4 4M6 12v7h12v-7"/>',heart:'<path d="M12 20s-7.500-4.600-7.500-10A4.200 4.200 0 0 1 12 7.500 4.200 4.200 0 0 1 19.500 10c0 5.400-7.500 10-7.500 10z"/>',
 chat:'<path d="M5 5h14v11H11l-4 3.500V16H5z"/>',check:'<path d="M5 12.500l4.500 4.500L19 7.500"/>',cog:'<path d="M4 7h10M18 7h2M4 17h4M12 17h8"/><circle cx="16" cy="7" r="2"/><circle cx="10" cy="17" r="2"/>',
 cam:'<path d="M4 8h4l1.500-2.500h5L16 8h4v11H4z"/><circle cx="12" cy="13" r="3.200"/>',mark:'<path d="M7 4h10v16l-5-4-5 4z"/>',more:'<path d="M6 12h.01M12 12h.01M18 12h.01"/>',
 nav:'<path d="M20 4L4 11l7 2 2 7z"/>',cal:'<rect x="4" y="5.500" width="16" height="14.500" rx="3"/><path d="M4 10h16M8.500 3.500v4M15.500 3.500v4"/>',tix:'<path d="M4 7h16v3.500a1.500 1.500 0 0 0 0 3V17H4v-3.500a1.500 1.500 0 0 0 0-3z"/>',
 eye:'<path d="M3 12s3.500-6 9-6 9 6 9 6-3.500 6-9 6-9-6-9-6z"/><circle cx="12" cy="12" r="2.500"/>',mail:'<rect x="4" y="6" width="16" height="12.500" rx="3"/><path d="M5 8l7 5 7-5"/>',lock:'<rect x="5" y="11" width="14" height="9" rx="3"/><path d="M8.500 11V8a3.500 3.500 0 0 1 7 0v3"/>',
 people:'<circle cx="9" cy="9" r="3.500"/><path d="M3 19c.6-3.300 3-5 6-5s5.400 1.700 6 5M15.500 6a3.300 3.300 0 0 1 0 6.200M18 14.800c1.600.8 2.600 2.200 3 4.200"/>',out:'<path d="M10 4H5v16h5M14 8l4 4-4 4M18 12H9"/>',doc:'<path d="M7 3.500h7l4 4V20.500H7z"/><path d="M10 12h5M10 16h5"/>',note:'<path d="M9 18V6l10-2v12"/><circle cx="6.500" cy="18" r="2.500"/><circle cx="16.500" cy="16" r="2.500"/>',off:'<path d="M3 9a13 13 0 0 1 18 0M6.500 13a8 8 0 0 1 11 0M12 17.500h.01M4 4l16 16"/>',star:'<path d="M12 4l2.400 5 5.600.700-4 3.900 1 5.400-5-2.700-5 2.700 1-5.400-4-3.900 5.600-.700z"/>'};
const ic=(n,s=24,c='currentColor',w=2.2)=>`<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="${n==='more'?3.5:w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" style="flex-shrink: 0">${I[n].replace(/(\w+)\/>/g,m=>m)}</svg>`;
const AV={M:['#FFE3D6','#8A2404'],D:['#DDF5EC','#0B4B39'],S:['#E3E8FF','#28368F'],J:['#F3E3FF','#5B2391'],A:['#FFEDBF','#5A4300'],P:['#FFD9E8','#7A1343']};
const av=(l,s=36,ring)=>`<div aria-hidden="true" style="width: ${s}px; height: ${s}px; box-sizing: border-box; border-radius: 50%; background: ${AV[l][0]}; color: ${AV[l][1]}; display: flex; align-items: center; justify-content: center; font-weight: 800; font-size: ${Math.round(s*.4)}px; flex-shrink: 0${ring?`; border: ${ring}`:''}">${l}</div>`;
const avs=(ls,s=28,bg='#FFFFFF')=>`<div style="display: flex">${ls.map((l,i)=>`<div style="margin-left: ${i?-8:0}px; border-radius: 50%; border: 2px solid ${bg}">${av(l,s)}</div>`).join('')}</div>`;
// band: the flat collectible. out=not collected yet
function band(s,{out,href='Wristband.dc.html',score=s.s,h=64,sub,tag='a',hole,rot=0}={}){
 const k=h/64,r=h/2,bg=out?'#FFFFFF':s.c;
 return `<${tag} ${tag==='a'?`href="${href}"`:''} style="display: flex; align-items: stretch; height: ${h}px; box-sizing: border-box; border-radius: ${r}px; overflow: hidden; background: ${bg}; color: ${INK}; ${out?`border: 2px dashed ${INK};`:''}${rot?`transform: rotate(${rot}deg);`:''} text-decoration: none">
<div style="width: ${h-(out?4:0)}px; flex-shrink: 0; display: flex; align-items: center; justify-content: center"><div style="width: ${48*k}px; height: ${48*k}px; border-radius: 50%; background: ${out?FILL:'#FFFFFF'}; display: flex; flex-direction: column; align-items: center; justify-content: center"><span style="font-size: ${Math.max(10,10*k)}px; line-height: ${12*k}px; font-weight: 800; letter-spacing: 0.6px">${s.m}</span><span style="font-size: ${19*k}px; line-height: ${20*k}px; font-weight: 800">${s.d}</span></div></div>
<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; justify-content: center; gap: 1px"><span style="font-size: ${Math.round(14*Math.min(k,1.25))}px; line-height: 1.250; font-weight: 800; letter-spacing: 0.3px; text-transform: uppercase; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">${s.n}</span><span style="font-size: 12px; line-height: 16px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">${sub||`${s.v} · ${s.y}`}</span></div>
<div style="width: ${Math.round(84*Math.min(k,1.3))}px; margin-left: 8px; flex-shrink: 0; display: flex; align-items: center; justify-content: center; background: ${out?pat(s.p,1,s.c):pat(s.p)}">${score===null||out?'':`<span style="min-width: ${44*k}px; height: ${40*k}px; box-sizing: border-box; padding: 0 ${8*k}px; border-radius: ${20*k}px; background: #FFFFFF; display: flex; align-items: center; justify-content: center; ${BG} font-size: ${24*k}px; line-height: 1">${hole||score}</span>`}</div>
</${tag}>`;}
// tower: the looped collectible, piled like the logo
const DX=[0,5,-4,3,-6,4,-2,6,-5,2,-3,5],RT=[-3,2.5,-2,3.5,-1,2,-3.5,1.5,-2.5,3,-1.5,4];
const dash=(p,w)=>({stripes:[w,`5 13`,''],dots:[w*.36,'0.1 13','round'],check:[w*.5,'9 9',''],bars:[w,'3 7',''],scales:[w*.3,'8 9','round'],lines:[w*.2,'','']})[p];
function ringG(s,rx,ry,w,bg){const d=dash(s.p,w);return `<ellipse rx="${rx}" ry="${ry}" fill="${bg}" stroke="${bg}" stroke-width="${w+5}"/><ellipse rx="${rx}" ry="${ry}" fill="none" stroke="${s.c}" stroke-width="${w}"/><ellipse rx="${rx}" ry="${ry}" fill="none" stroke="${INK}" stroke-width="${d[0]}"${d[1]?` stroke-dasharray="${d[1]}"`:''}${d[2]?` stroke-linecap="${d[2]}"`:''}/>`;}
function tower(list,{rx=92,ry=30,w=20,gap=17,bg='#FFFFFF',label,drop,style='',ghost}={}){
 const W=2*(rx+w+10),top=ry+w/2+14,H=top*2+gap*(list.length-1);
 return `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" role="img" aria-label="${label||`A stack of ${list.length} wristbands`}" style="display: block; flex-shrink: 0; overflow: visible; ${style}">${list.map((s,i)=>{const y=H-top-gap*i,t=`translate(${W/2+DX[i%12]*rx/92} ${y}) rotate(${RT[i%12]})`,g=ghost&&ghost(s)?`<ellipse rx="${rx}" ry="${ry}" fill="${bg}" stroke="${bg}" stroke-width="${w+5}"/><ellipse rx="${rx}" ry="${ry}" fill="none" stroke="#E1E1E8" stroke-width="${w}"/>`:ringG(s,rx,ry,w,bg);return `<g transform="${t}">${drop&&i===list.length-1?`<g class="drop">${g}</g>`:g}</g>`}).join('')}</svg>`;}
const ring=(s,sz=44,bg='#FFFFFF')=>`<svg width="${sz}" height="${sz}" viewBox="-50 -50 100 100" aria-hidden="true" style="flex-shrink: 0"><g transform="rotate(-10)">${ringG(s,36,20,15,bg)}</g></svg>`;
// generated poster for shows without artwork
const poster=(s,w,h,{fs=Math.round(w/5.2),r=20,cap=true,big=1.6}={})=>`<div style="width: ${typeof w==='number'?w+'px':w}; height: ${h}px; flex-shrink: 0; border-radius: ${r}px; overflow: hidden; background: ${s.c}; position: relative; color: ${INK}"><div aria-hidden="true" style="position: absolute; left: 0; right: 0; top: 0; height: ${cap?52:100}%; background: ${pat(s.p,big)}"></div>${cap?`<div style="position: absolute; left: 0; right: 0; bottom: 0; height: 48%; box-sizing: border-box; padding: 0 ${Math.max(6,w*.08)}px; display: flex; align-items: center; ${BG} font-size: ${fs}px; line-height: 0.980; background: ${s.c}">${s.n}</div>`:''}</div>`;
// drawn crowd, stands in for people's photos
function crowd(col,w,h,seed=1,{r=18,label='Photo from the show',style=''}={}){const ty=h>w*1.4?-265:-10;let x=seed*97%233,rnd=()=>(x=(x*73+41)%233)/233;let heads='',arms='';
 for(let row=0;row<2;row++)for(let i=-1;i<9;i++){const cx=i*38+rnd()*18+row*18,cy=196+row*26+rnd()*14,rr=15+rnd()*5+row*3;heads+=`<circle cx="${cx.toFixed(0)}" cy="${cy.toFixed(0)}" r="${rr.toFixed(0)}"/><rect x="${(cx-rr*1.4).toFixed(0)}" y="${(cy+rr*.8).toFixed(0)}" width="${(rr*2.8).toFixed(0)}" height="80" rx="14"/>`;if(rnd()>.45)arms+=`<path d="M${(cx+14).toFixed(0)} ${(cy+30).toFixed(0)}L${(cx+18+rnd()*16).toFixed(0)} ${(cy-48-rnd()*22).toFixed(0)}"/>`;}
 const b=[40,120,200,270].map((px,i)=>`<path d="M${px} ${ty}L${px-70+rnd()*60} 260h${60+rnd()*40}z" fill="${i%2?'#FFFFFF':col}" opacity="${i%2?.16:.6}"/>`).join('');
 return `<svg width="${w}" height="${h}" viewBox="0 ${ty<-10?-257:0} 300 ${ty<-10?517:260}" preserveAspectRatio="xMidYMax slice" role="img" aria-label="${label}" style="display: block; flex-shrink: 0; border-radius: ${r}px; background: #241B38; ${style}">${b}<ellipse cx="150" cy="190" rx="120" ry="34" fill="${col}"/><g fill="${INK}" stroke="none">${heads}</g><g stroke="${INK}" stroke-width="11" stroke-linecap="round">${arms}</g></svg>`;}
const mark=(sz,a=INK,m=OR)=>`<svg width="${sz}" height="${sz}" viewBox="20 30 160 140" aria-hidden="true" style="flex-shrink: 0"><g fill="none" stroke-width="22"><ellipse cx="100" cy="62" rx="60" ry="21" stroke="${a}" transform="rotate(-8 100 62)"/><ellipse cx="100" cy="100" rx="60" ry="21" stroke="${m}" transform="rotate(6 100 100)"/><ellipse cx="100" cy="138" rx="60" ry="21" stroke="${a}" transform="rotate(-6 100 138)"/></g></svg>`;
const btn=(t,{href,kind='ink',h=54,style='',icon='',on}={})=>{const k={ink:`background: ${INK}; color: #FFFFFF`,orange:`background: ${OR}; color: #FFFFFF`,fill:`background: ${FILL}; color: ${INK}`,white:`background: #FFFFFF; color: ${INK}`,line:`background: #FFFFFF; color: ${INK}; box-shadow: inset 0 0 0 1.5px #D9D9E0`}[kind];const st=`display: flex; align-items: center; justify-content: center; gap: 8px; height: ${h}px; box-sizing: border-box; padding: 0 ${h>46?22:16}px; border: 0; border-radius: ${h/2}px; ${k}; font-family: inherit; font-size: ${h>46?17:14}px; font-weight: 800; white-space: nowrap; cursor: pointer; ${style}`;return href?`<a href="${href}" style="${st}">${icon}${t}</a>`:`<button type="button"${on?` onClick="{{ ${on} }}"`:''} style="${st}">${icon}${t}</button>`;};
const ib=(n,l,{href,bg=FILL,c=INK,dot,on}={})=>{const st=`position: relative; width: 44px; height: 44px; border: 0; border-radius: 22px; background: ${bg}; color: ${c}; display: flex; align-items: center; justify-content: center; flex-shrink: 0; padding: 0; cursor: pointer`;const d=dot?`<span style="position: absolute; right: 9px; top: 8px; width: 9px; height: 9px; border-radius: 50%; background: ${OR}; border: 2px solid #FFFFFF"></span>`:'';return href?`<a href="${href}" aria-label="${l}" style="${st}">${ic(n,22)}${d}</a>`:`<button type="button" aria-label="${l}" style="${st}">${ic(n,22)}${d}</button>`;};
const h1=(t,s=36,x='')=>`<h1 style="margin: 0; ${BG} font-size: ${s}px; line-height: 1.040; text-wrap: balance; ${x}">${t}</h1>`;
const h2=(t,r='')=>`<div style="display: flex; align-items: center; justify-content: space-between; gap: 12px"><h2 style="margin: 0; font-size: 18px; line-height: 24px; font-weight: 800; letter-spacing: -0.3px">${t}</h2>${r}</div>`;
const cap=(t,x='')=>`<span style="font-size: 13px; line-height: 18px; font-weight: 600; color: ${GR}; ${x}">${t}</span>`;
const body=(t,x='')=>`<p style="margin: 0; font-size: 15px; line-height: 22px; font-weight: 500; ${x}">${t}</p>`;
const chip=(t,on,x='')=>`<button type="button" style="height: 44px; padding: 0 16px; border: 0; border-radius: 22px; background: ${on?INK:FILL}; color: ${on?'#FFFFFF':INK}; font-family: inherit; font-size: 14px; font-weight: 700; white-space: nowrap; flex-shrink: 0; ${x}">${t}</button>`;
const hr=`<div style="height: 1px; background: ${LINE}"></div>`;
const col=(g,x,...c)=>`<div style="display: flex; flex-direction: column; gap: ${g}px; ${x}">${c.join('\n')}</div>`;
const row=(g,x,...c)=>`<div style="display: flex; align-items: center; gap: ${g}px; ${x}">${c.join('\n')}</div>`;
const tabs=a=>`<nav aria-label="Main" style="position: absolute; left: 20px; right: 20px; bottom: 24px; display: flex; gap: 12px; align-items: center"><div style="flex: 1; height: 64px; box-sizing: border-box; padding: 5px; border-radius: 32px; background: #FFFFFF; box-shadow: 0 10px 30px rgba(20,20,40,0.16), 0 0 0 1px rgba(20,20,40,0.04); display: flex">${[['Feed','feed','Main'],['Explore','map','Explore'],['Stack','stack','Stack']].map(([t,i,f])=>`<a href="${f}.dc.html"${a===t?' aria-current="page"':''} style="flex: 1; border-radius: 27px; background: ${a===t?FILL:'transparent'}; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 1px; font-size: 11px; line-height: 14px; font-weight: ${a===t?800:600}; color: ${a===t?INK:'#4A4A55'}">${ic(i,24,'currentColor',a===t?2.8:2)}${t}</a>`).join('')}</div><a href="Search.dc.html" aria-label="Log a show" style="width: 64px; height: 64px; border-radius: 32px; background: ${OR}; color: #FFFFFF; display: flex; align-items: center; justify-content: center; box-shadow: 0 10px 24px rgba(228,65,10,0.32)">${ic('plus',28,'#FFFFFF',3)}</a></nav>`;
const foot=(...c)=>`<div style="flex-shrink: 0; padding: 12px 20px 34px; background: #FFFFFF; border-top: 1px solid ${LINE}; display: flex; flex-direction: column; gap: 10px">${c.join('')}</div>`;
const scroll=(g,...c)=>`<div style="flex: 1; min-height: 0; overflow-y: auto; padding: 8px 20px 120px; display: flex; flex-direction: column; gap: ${g}px">${c.map(x=>x.replace(/^<(\w+)([^>]*) style="/,'<$1$2 style="flex-shrink: 0; ')).join('\n')}</div>`;
const OUT=path.join(__dirname,'project');const boards={};
function S(f,t,html,{bg='#FFFFFF',fg=INK,js='return {};',state='',css='',w=390,h=844,play=true,top=54}={}){
 fs.writeFileSync(path.join(OUT,f+'.dc.html'),`<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>${t}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Bagel+Fat+One&amp;family=Bricolage+Grotesque:opsz,wght@12..96,800&amp;family=Plus+Jakarta+Sans:wght@500;600;700;800&amp;display=swap">
<style>
body{margin:0}
a{color:inherit;text-decoration:none}a:hover{opacity:.86}
${css}</style>
</helmet>
<div style="width: ${w}px; height: ${h}px; box-sizing: border-box; padding-top: ${top}px; background: ${bg}; color: ${fg}; font-family: 'Plus Jakarta Sans', system-ui, sans-serif; font-variant-numeric: tabular-nums; position: relative; overflow: hidden; display: flex; flex-direction: column">
${html}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":${w},"height":${h}}}'>
class Component extends DCLogic {
${state?`state = ${state};\n`:''}renderVals() {
${js}
}
}
</script>
</body>
</html>
`);boards[f]={t,w,h,play};}
module.exports={WM,INK,GR,OR,LINE,FILL,C,BG,pat,SH,ALL,RANK,ic,av,avs,band,tower,ring,poster,crowd,mark,btn,ib,h1,h2,cap,body,chip,hr,col,row,tabs,foot,scroll,S,boards,OUT,fs,path,ringG};
