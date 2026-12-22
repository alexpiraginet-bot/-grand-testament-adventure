/**
 * Optional desktop edition. Node 24, loopback only. No native libraries are
 * downloaded or shipped. An optional, user-supplied local worker consumes a
 * raw colour frame and the actual camera/object motion of that same render.
 */
import http from 'node:http';
import path from 'node:path';
import {createReadStream, existsSync, statSync} from 'node:fs';
import {createHash, randomBytes} from 'node:crypto';
import {spawn} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {once} from 'node:events';

const trusted='a18116a1115aaf902ae5f2bf2449b4d427f9e52bd6c1db0759acd38da993003b';
const signature='6f0590d81677484f4ecdfaa5c44fc2a0e1a3835d33eefc59d656e6c3bcf35f6a';
async function digest(file) {
  const hash=createHash('sha256');
  for await(const chunk of createReadStream(file)) hash.update(chunk);
  return hash.digest('hex');
}
function rawReader(stream) {
  const parts=stream[Symbol.asyncIterator]();
  let next=Buffer.alloc(0);
  return async size=>{
    const data=Buffer.allocUnsafe(size);
    for(let offset=0;offset<size;){
      if(!next.length) {
        const chunk=await parts.next();
        if(chunk.done)throw new Error('O módulo local encerrou a sessão.');
        next=chunk.value;
      }
      const n=next.copy(data,offset,0,size-offset);
      offset+=n;
      next=next.subarray(n);
    }
    return data;
  };
}
function deadline(promise,ms) {
  let timer;
  return Promise.race([promise,new Promise((_,fail)=>{timer=setTimeout(()=>fail(new Error('Tempo de resposta esgotado.')),ms);})]).finally(()=>clearTimeout(timer));
}
export async function workerSession(root,height) {
  if(process.platform!=='win32')throw new Error('O módulo requer Windows.');
  const exe=path.join(root,'Motor','LimiarNeural.exe');
  const packageFile=path.join(root,'Producao','Entrada','VE3.zip');
  if(![720,1080,1440].includes(height)||await digest(exe)!==trusted||await digest(packageFile)!==signature)throw new Error('Verifique o módulo e os arquivos locais antes de usar.');
  const width=height*16/9;
  const child=spawn(exe,['--'+height],{cwd:root,stdio:['pipe','pipe','inherit'],windowsHide:true});
  const input=child.stdin,read=rawReader(child.stdout);
  const pixels=4*width*height;
  let index=0,closed=false;
  input.on('error',()=>{closed=true;});
  child.on('error',()=>{closed=true;});
  const close=()=>{if(!closed){closed=true;input.end(Buffer.from([255]));}};
  try {
    const hello=await deadline(read(12),65000);
    if(hello.readUInt32LE()!==0x354b4f4c||hello.readUInt32LE(4)!==width||hello.readUInt32LE(8)!==height)throw new Error('Incompatibilidade de formato.');
  } catch(e){close();throw e;}
  return {close,pixels,async submit(packet){
    if(closed||packet.length!==1+2*pixels||![2,3].includes(packet[0]))throw new Error('Imagem ou vetores inválidos.');
    if(!input.write(packet))await deadline(once(input,'drain'),12000);
    const reply=await deadline(read(16+pixels),25000);
    if(reply.readUInt32LE()!==0x4e525831||reply.readUInt32LE(4)!==index++)throw new Error('Quadros fora de ordem.');
    return reply;
  }};
}
const types={html:'text/html; charset=utf-8',js:'text/javascript',css:'text/css',bin:'application/octet-stream',json:'application/json',webp:'image/webp',png:'image/png',jpg:'image/jpeg',svg:'image/svg+xml',ogg:'audio/ogg',mp3:'audio/mpeg',wav:'audio/wav',glb:'model/gltf-binary',woff2:'font/woff2',ttf:'font/ttf',wasm:'application/wasm'};
function status(res,code,msg=''){res.writeHead(code,{'Content-Type':'text/plain;charset=utf-8'});res.end(msg);}
export async function localGame({dist=path.resolve('dist'),root,height=1080,port=4876,extra='',onFrame}={}) {
  dist=path.resolve(dist);
  if(!existsSync(path.join(dist,'index.html')))throw new Error('Compile o jogo primeiro.');
  const secret=randomBytes(24).toString('hex');
  const origin='http://127.0.0.1:'+port;
  const framePath='/__local/frame/'+secret;
  const link=origin+'/?'+extra+(root?'#nr='+height+'.'+secret:'');
  let session=null,lock=false,closed=false;
  const stop=()=>{session?.close();session=null;};
  const server=http.createServer(async(req,res)=>{
    res.setHeader('Referrer-Policy','no-referrer');
    res.setHeader('Cross-Origin-Resource-Policy','same-origin');
    res.setHeader('X-Content-Type-Options','nosniff');
    res.setHeader('X-Frame-Options','DENY');
    res.setHeader('Cache-Control','no-store');
    if(req.headers.host!=='127.0.0.1:'+port||closed)return status(res,403);
    if(req.method==='POST'){
      if(!root||req.url!==framePath||req.headers.origin!==origin||req.headers['content-type']!=='application/octet-stream')return status(res,403);
      if(lock)return status(res,429);
      const bytes=(height*16/9)*height*8+1;
      if(Number(req.headers['content-length'])!==bytes)return status(res,400);
      lock=true;
      const started=performance.now();
      try {
        const packet=Buffer.allocUnsafe(bytes);
        let n=0;
        for await(const data of req){
          if(n+data.length>bytes)return status(res,413);
          n+=data.copy(packet,n);
        }
        if(n!==bytes||![2,3].includes(packet[0]))return status(res,400);
        session??=await workerSession(root,height);
        if(closed){stop();return status(res,503);}
        const submitted=performance.now();
        const reply=await session.submit(packet);
        const received=performance.now();
        if(onFrame)await onFrame(packet,reply);
        res.writeHead(200,{'Content-Type':'application/octet-stream','Content-Length':reply.length,
          'Server-Timing':'body;dur='+(submitted-started).toFixed(2)+', pipe;dur='+(received-submitted).toFixed(2)});
        res.end(reply);
      } catch(e){
        // Closing a browser during an upload is an intentional cancellation.
        if(!closed&&!req.destroyed)console.error('Modo nativo mantido.',e.message);
        stop();status(res,503,'O módulo não respondeu.');
      } finally{lock=false;}
      return;
    }
    if(!['GET','HEAD'].includes(req.method))return status(res,405);
    try{
      const url=new URL(req.url,origin);
      const name=decodeURIComponent(url.pathname);
      if(name.includes('\\')||name.split('/').some(v=>v.startsWith('.'))||name.includes(':'))return status(res,400);
      const file=path.resolve(dist,name==='/'?'index.html':'.'+name);
      if(!file.startsWith(dist+path.sep))return status(res,403);
      const st=statSync(file);
      if(!st.isFile())return status(res,404);
      res.writeHead(200,{'Content-Type':types[path.extname(file).slice(1)]||'application/octet-stream','Content-Length':st.size});
      if(req.method==='HEAD')return res.end();
      createReadStream(file).on('error',()=>res.destroy()).pipe(res);
    }catch{status(res,404);}
  });
  server.requestTimeout=30000;
  server.listen(port,'127.0.0.1');
  await once(server,'listening');
  const close=()=>{closed=true;server.close();server.closeAllConnections();stop();};
  return {link,close};
}

if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const root=process.env.CAFARNAUM_NR;
  const height=Number(process.argv[2]||1080);
  const game=await localGame({root,height});
  console.log('Cafarnaum no PC. Use Ctrl+C para encerrar o jogo local.');
  if(process.platform==='win32'){
    spawn('rundll32.exe',['url.dll,FileProtocolHandler',game.link],{windowsHide:true,stdio:'ignore'}).unref();
  }else console.log('Abra http://127.0.0.1:4876');
  for(const sig of ['SIGINT','SIGTERM'])process.once(sig,game.close);
}
