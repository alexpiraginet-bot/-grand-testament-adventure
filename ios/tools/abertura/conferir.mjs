import fs from 'fs';import {execFileSync} from 'child_process';
const r=JSON.parse(fs.readFileSync(process.argv[2]+'/roteiro.json')),z=process.argv[3];
const t=execFileSync('unzip',['-p',z,'porbr2018_vpl.txt'],{maxBuffer:9e7}).toString().split(/\r?\n/);
let ok=0;for(const x of r.textos){const l=t.find(l=>l.startsWith(x.chave+' '));if(l&&l.slice(x.chave.length+1).includes(x.texto))ok++;else console.log('DIFERENTE',x.chave,l)}
console.log(ok+' de '+r.textos.length+' trechos são literais');
