/* Native SWME display-list bridge. Only this closure can receive the host's
 * messages. No file handles, OS functions or module loader are registered. */
(()=>{
'use strict'
const handlers=new Set(),parse=JSON.parse,stringify=JSON.stringify
let state={},w=0,h=0,present=false,ops=[],calls=[],token=0
const emit=(op,value)=>{if(calls.length>=40)throw Error('command budget');calls.push({op,value,token:++token});return token}
function point(m,x,y){return [m[0]*x+m[2]*y+m[4],m[1]*x+m[3]*y+m[5]]}
function add(...op){if(ops.length>=12000)throw Error('draw budget');ops.push(op)}
const clamp=(a,b,t)=>Math.max(a,Math.min(b,t))
const gradient=(...v)=>({v,stops:[],addColorStop(t,c){this.stops.push([t,c])}})
class Path{
 constructor(d){this.d=d||''}
}
globalThis.Path2D=Path
function svg(s,c){
 const a=s.match(/[A-Za-z]|-?\d+(?:\.\d+)?/g)||[]
 let i=0,k='',x=0,y=0
 const n=()=>Number(a[i++])
 while(i<a.length){
  if(isNaN(+a[i]))k=a[i++]
  if(k==='M'){c.moveTo(x=n(),y=n());k='L'}
  else if(k==='L')c.lineTo(x=n(),y=n())
  else if(k==='H')c.lineTo(x=n(),y)
  else if(k==='V')c.lineTo(x,y=n())
  else if(k==='Q')c.quadraticCurveTo(n(),n(),x=n(),y=n())
  else if(k==='C')c.bezierCurveTo(n(),n(),n(),n(),x=n(),y=n())
  else if(k==='A'){
   const r=n();n();n();const big=n(),cw=n(),u=n(),v=n(),d=Math.hypot(x-u,y-v)||1
   const z=Math.sqrt(Math.max(0,r*r-d*d/4))*(big===cw?-1:1)/d
   const X=(x+u)/2+(y-v)*z,Y=(y+v)/2+(u-x)*z
   c.arc(X,Y,r,Math.atan2(y-Y,x-X),Math.atan2(v-Y,u-X),!cw)
   x=u;y=v
  } else if(k==='Z'){c.closePath();k=''}
  else break
 }
}
let m=[1,0,0,1,0,0],stack=[],path=[],cur=null,clip=null
const scale=()=>Math.hypot(m[0],m[1])
function push(x,y){
 const p=point(m,x,y)
 if(!cur){cur=[];path.push(cur)}
 if(cur.length>32768)throw Error('path budget')
 cur.push(...p)
}
function curve(t){
 if(!cur)return
 let [x,y]=cur.slice(-2)
 for(let i=1;i<=8;i++){
  const f=i/8,a=1-f,b=t.length===4
  cur.push(...[0,1].map(j=>b?a*a*(j?y:x)+2*f*a*t[j]+f*f*t[j+2]:
    a*a*a*(j?y:x)+3*a*a*f*t[j]+3*a*f*f*t[j+2]+f*f*f*t[j+4]))
 }
}
const ctx={
 fillStyle:'#000000',strokeStyle:'#000000',lineWidth:1,font:'12px sans',globalAlpha:1,
 textAlign:'left',textBaseline:'alphabetic',lineCap:'butt',lineJoin:'miter',
 save(){if(stack.length>128)throw Error('depth');stack.push([m,clip,{...this}])},
 restore(){if(stack.length){let z;[m,clip,z]=stack.pop();Object.assign(this,z)}},
 setTransform(...a){m=a},resetTransform(){m=[1,0,0,1,0,0]},
 transform(a,b,c,d,x,y){m=[a*m[0]+b*m[2],a*m[1]+b*m[3],c*m[0]+d*m[2],c*m[1]+d*m[3],...point(m,x,y)]},
 scale(x,y){this.transform(x,0,0,y,0,0)},translate(x,y){this.transform(1,0,0,1,x,y)},
 rotate(a){this.transform(Math.cos(a),Math.sin(a),-Math.sin(a),Math.cos(a),0,0)},
 createLinearGradient:gradient,createRadialGradient:gradient,setLineDash(a){this.dashes=a},
 beginPath(){path=[];cur=null},closePath(){if(cur)cur.push(...cur.slice(0,2))},
 moveTo(x,y){cur=null;push(x,y)},lineTo:push,
 quadraticCurveTo(a,b,x,y){curve([...point(m,a,b),...point(m,x,y)])},
 bezierCurveTo(a,b,c,d,x,y){curve([...point(m,a,b),...point(m,c,d),...point(m,x,y)])},
 rect(x,y,w,h){this.roundRect(x,y,w,h,0)},
 roundRect(x,y,w,h,r){
  const [a,b]=point(m,x,y),[u,v]=point(m,x+w,y+h)
  path.push({r:[Math.min(a,u),Math.min(b,v),Math.abs(a-u),Math.abs(b-v),Number(r)*scale()]});cur=null
 },
 arc(x,y,r,a,b,ccw=false){
  if(!cur&&Math.abs(b-a)>=Math.PI*2-.00001){path.push({c:[...point(m,x,y),r*scale()]});return}
  const z=Math.PI*2,d=ccw?-((a-b+z)%z):(b-a+z)%z,N=clamp(6,104,Math.ceil(Math.abs(d)*Math.sqrt(r*scale()+1)*1.45))
  for(let j=0;j<=N;j++){let t=a+d*j/N;push(x+r*Math.cos(t),y+r*Math.sin(t))}
 },
 clip(){const p=path[0];if(!p)return;clip=p.r?p.r.slice(0,4):p.c?[p.c[0]-p.c[2],p.c[1]-p.c[2],2*p.c[2],2*p.c[2],1]:clip},
 fill(p){paint(p,this.fillStyle,0)},stroke(p){paint(p,this.strokeStyle,this.lineWidth*scale())},
 clearRect(){ops=[]},
 fillRect(x,y,w,h){rectangle(x,y,w,h,this.fillStyle,0)},
 strokeRect(x,y,w,h){rectangle(x,y,w,h,this.strokeStyle,this.lineWidth*scale())},
 fillText(t,x,y,max=10000){
  const size=Number((this.font.match(/([\d.]+)px/)||[])[1])||12
  add('t',this.fillStyle,this.globalAlpha,clip,point(m,x,y),String(t).slice(0,512),size*scale(),/bold|[6-9]\d\d /.test(this.font),/mono|Consolas/.test(this.font),this.textAlign,this.textBaseline,max*scale())
 },
 measureText(t){return {width:String(t).length*(parseFloat(this.font.match(/[\d.]+px/)?.[0])||12)*.57}}
}
function rectangle(x,y,w,h,c,d){
 const [a,b]=point(m,x,y),[u,v]=point(m,x+w,y+h)
 add('r',c,ctx.globalAlpha,clip,[Math.min(a,u),Math.min(b,v),Math.abs(a-u),Math.abs(b-v),0],d)
}
const symbols={"M6 3L21 12 6 21Z":"play","M6 4H10V20H6ZM14 4H18V20H14Z":"pause","M5 4V20M20 4L9 12 20 20Z":"start","M9 5 3 11 9 17M4 11H15Q21 11 21 19":"undo","M15 5 21 11 15 17M20 11H9Q3 11 3 19":"redo","M3 21L8 20 21 7 17 3 4 16ZM14 6L18 10":"pen","M4 3L7 20 11 15 15 21 19 18 15 12 21 10Z":"pointer","M5 12V6Q7 4 9 6V12M9 7V4Q11 1 13 4V12M13 6Q15 3 17 6V12M17 9Q20 7 20 10V15Q20 19 17 22H9L2 14Q1 10 5 13L7 15":"hand","M4 4H20V20H4ZM4 10H20M10 4V20":"grid","M14 2L4 14H11L10 22 20 10H13Z":"fx","M8 8H21V21H8ZM16 5V3H3V16H5":"multi","M3 6H21M5 6L7 21H17L19 6M9 6V3H15V6M10 10V17M14 10V17":"trash","M3 7H11M16 7H21M3 17H7M12 17H21M11 4H16V10H11ZM7 14H12V20H7Z":"roll","M2 10V14M6 6V18M10 3V21M14 8V16M18 5V19M22 10V14":"wave","M8 17V6L20 3V15M8 17A3 3 0 1 1 2 17 3 3 0 1 1 8 17M20 15A3 3 0 1 1 14 15 3 3 0 1 1 20 15":"music","M4 12H20M12 4V20":"plus","M4 12H20":"minus","M6 9L12 15 18 9":"down"}
function paint(p,c,d){
 if(p instanceof Path&&Object.hasOwn(symbols,p.d)&&m[1]===0&&m[0]>0&&m[3]>0){
  add('i',c,ctx.globalAlpha,clip,[...point(m,12,12),24*scale()],symbols[p.d]);return
 }
 if(p instanceof Path){ctx.beginPath();svg(p.d,ctx)}
 for(let q of path){
  if(q.r)add('r',c,ctx.globalAlpha,clip,q.r,d)
  else if(q.c)add('c',c,ctx.globalAlpha,clip,q.c,d)
  else if(q.length>=4)add('p',c,ctx.globalAlpha,clip,q.slice(),d)
 }
}
globalThis.swme=Object.freeze({
 version:'1.3',theme:()=>({...state.theme}),settings:()=>({...state.settings}),state:()=>state,getChart:()=>state.chart,getGrid:()=>state.grid,getPlayback:()=>state.playback,
 getSelection:()=>state.selection?.slice(),color:(k,fallback='#808080')=>state.theme?.[k]??fallback,getSettings:()=>state.settings,
 canvas:()=>({ctx,width:w,height:h}),present:()=>{present=true},
 command:v=>emit('command',v),setting:(key,value)=>emit('setting',{key,value}),
 on:f=>{handlers.add(f);return ()=>handlers.delete(f)},onTopic:(t,f)=>swme.on((k,e)=>{if(k==='state'&&[t,'init'].includes(e.topic))f(state,e.topic)}),
 launchDOS:()=>emit("launchDOS",null),getJSON:url=>emit('getJSON',url),openExternal:url=>emit('openExternal',url),requestExtended:()=>emit('requestExtended',null),inspect:()=>emit('inspect',null),offerLayout:l=>emit('offerLayout',l),
 setExtension:(id,enabled)=>emit('setExtension',{id,enabled})
})
const fire=(k,e)=>{for(let f of handlers)f(k,e)}
return wire=>{
 const batch=parse(wire)
 present=false;ops=[]
 for(const [type,value] of batch){
  if(type==='resize'){w=value.width;h=value.height;ctx.resetTransform();clip=null;stack=[]}
  if(type==='state')state={...state,...value}
  ops=[];fire(type,value)
  if(present&&ops.length)frame=ops
 }
 const out=stringify({ops:present?frame:null,calls})
 calls=[];frame=null
 return out
}
var frame
})()
