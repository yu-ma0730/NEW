// 使い方: node render.js 出力.mp4   （確認画像だけ: node render.js --stills フォルダ）
const {chromium}=require('playwright'),{spawnSync}=require('child_process'),fs=require('fs'),os=require('os'),path=require('path');
(async()=>{const st=process.argv[2]==='--stills',dir=st?process.argv[3]:fs.mkdtempSync(path.join(os.tmpdir(),'reel-'));
const FPS=30,ts=st?[0,1.2,2.6,4.6,7.8,10.8,14]:Array.from({length:450},(_,i)=>i/FPS);fs.mkdirSync(dir,{recursive:true});
const b=await chromium.launch();let n=0;
await Promise.all([0,1,2].map(async()=>{const p=await b.newPage({viewport:{width:1080,height:1920}});p.on('pageerror',e=>{console.error(e);process.exit(1)});
 await p.goto('file://'+path.join(__dirname,'scene.html'));await p.evaluate(()=>ready.then(()=>0));
 while(n<ts.length){const i=n++;const d=await p.evaluate(t=>{seek(t);return document.getElementById('c').toDataURL('image/jpeg',.95)},ts[i]);
 fs.writeFileSync(path.join(dir,String(i).padStart(4,'0')+'.jpg'),Buffer.from(d.split(',')[1],'base64'))}}));await b.close();
if(!st){const w=path.join(dir,'s.wav');for(const [c,a] of [['python3',[path.join(__dirname,'sound.py'),w]],['ffmpeg',['-y','-v','error','-framerate','30','-i',path.join(dir,'%04d.jpg'),'-i',w,'-c:v','libx264','-crf','19','-pix_fmt','yuv420p','-vf','scale=out_color_matrix=bt709:out_range=tv','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-c:a','aac','-b:a','160k','-t','15','-movflags','+faststart',process.argv[2]]]]){const r=spawnSync(c,a,{stdio:'inherit'});if(r.status)process.exit(1)}fs.rmSync(dir,{recursive:true})}
})();
