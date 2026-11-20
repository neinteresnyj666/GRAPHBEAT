import fs from 'node:fs';
const html = `<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;width:100%;height:100%;overflow:hidden;background:#10100f}iframe{width:100%;height:100%;border:0}.tools{position:fixed;right:8px;bottom:8px;z-index:20;background:#202020;color:white;padding:10px;border:1px solid #777;font:12px monospace;max-width:320px}button{padding:6px}pre{white-space:pre-wrap;margin:5px 0 0}
</style></head><body><iframe src="./?motion-review=1" title="Ostinato motion review"></iframe><div class="tools"><button id="record">Record 6 seconds</button><pre id="result">Ready</pre></div><script>
let recording=false,frames=[],tasks=[],last=0;
const result=document.querySelector('#result');
try{new PerformanceObserver(list=>{if(recording)tasks.push(...list.getEntries().map(e=>e.duration))}).observe({type:'longtask',buffered:false})}catch{}
function frame(t){if(recording&&last)frames.push(t-last);last=t;requestAnimationFrame(frame)}requestAnimationFrame(frame);
document.querySelector('#record').onclick=()=>{frames=[];tasks=[];last=0;recording=true;result.textContent='Recording';setTimeout(()=>{recording=false;const s=[...frames].sort((a,b)=>a-b);result.textContent=JSON.stringify({samples:s.length,p95:s[Math.floor(s.length*.95)],max:s.at(-1),longTasks:tasks.length,maxLongTask:Math.max(0,...tasks),viewport:[innerWidth,innerHeight],dpr:devicePixelRatio,userAgent:navigator.userAgent},null,2)},6000)};
</script></body></html>`;
fs.writeFileSync(new URL('../build/web/motion-review.html', import.meta.url), html);
