// Run after a Web build. This creates a test-only page that observes the real
// Web Audio scheduling API; it does not modify production app code or assets.
import fs from 'node:fs';
const index=fs.readFileSync('build/web/index.html','utf8');
const observer=`<script>
const audit=[];
const originalStart=AudioBufferSourceNode.prototype.start;
AudioBufferSourceNode.prototype.start=function(when,...args){
 audit.push({when:when,length:this.buffer.length});
 const node=document.getElementById('notation-audio-events');
 if(node)node.textContent=JSON.stringify(audit);
 return originalStart.call(this,when,...args);
};
document.addEventListener('DOMContentLoaded',()=>{
 const out=document.createElement('output');out.id='notation-audio-events';
 out.style.display='none';out.textContent='[]';document.body.appendChild(out);
});
</script>`;
fs.writeFileSync('build/web/notation-audio-audit.html',index.replace('<head>','<head>'+observer));
console.log('Open /notation-audio-audit.html; read #notation-audio-events after playback.');
